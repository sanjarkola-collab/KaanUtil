# ==============================================================================
#  KAANUTIL MASTERPIECE POWERSHELL PROFILE (v4.4 PRO RESILIENT EDITION)
#  DOCTRINE: Low Ping | High FPS | Zero DNS Leaks | 5-Engine Speed
# ==============================================================================
#
#  BOLUMLER (her biri #region ile katlanabilir):
#    [1] Core & Environment Init
#    [2] PSReadLine & Smart Prediction
#    [3] Terminal & Unix Aliases
#    [4] System & Admin Tools
#    [5] Network, Ping & Speed Tools
#    [6] Fast JSON Engine
#    [7] KaanUtil Lazy-Load Bridge
#    [8] Help & Banner Menu
#
#  Acilista yalniz [1], [2] ve [8]in son satiri calisir; geri kalan her sey fonksiyon
#  tanimidir ve yalniz cagrildiginda calisir. Ag ya da WMI/CIM sorgusu yapan hicbir sey
#  acilista calismaz.
# ==============================================================================

#region [1] Core & Environment Init
# ==============================================================================
#  [1] CORE & ENVIRONMENT INIT
#  Tekil calisma kilidi, sessiz iz tamponu, profil yenileme, UTF-8 konsol, ilerleme cubugu, eski alias temizligi.
# ==============================================================================

# -- Tekil Calisma / Idempotency Kilidi (Cift Calismayi Onler)
if ($global:KaanProfileLoaded) { return }

$global:KaanProfileLoaded = $true

# -- Sessiz Telemetri Izi
# Profil HER kabuk acilisinda calisir. Bir hatayi dogrudan konsola basmak
# her yeni pencerede gurultu uretecegi icin hatalar sessizce halka tamponuna
# yazilir ve `kaantrace` ile incelenir. Kullanicinin ACIKCA cagirdigi
# komutlarda (myip, dnsleak) ayrica Write-Warning kullanilir; orada
# sessizlik kafa karistirici olur.
$global:KaanProfileTrace = [System.Collections.Generic.List[string]]::new()

function global:Write-KaanProfileTrace {
    [CmdletBinding()]
    param([string]$Scope, [string]$Message)
    $entry = "[{0}] [{1}] {2}" -f (Get-Date -Format "HH:mm:ss"), $Scope, $Message
    if ($global:KaanProfileTrace.Count -ge 200) { $global:KaanProfileTrace.RemoveAt(0) }
    $global:KaanProfileTrace.Add($entry)
    Write-Verbose $entry
}

function global:kaantrace {
    [CmdletBinding()]
    param()
    if ($global:KaanProfileTrace.Count -eq 0) {
        Write-Host "  Profil izi bos - kaydedilmis hata yok." -ForegroundColor Green
        return
    }
    $global:KaanProfileTrace | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkYellow }
}

function global:reload-profile {
    <#
    .SYNOPSIS
        Profil dosyalarini terminali kapatmadan yeniden yukler.
    .DESCRIPTION
        Kabugun acilista okudugu dosyalar ayni sirayla okunur (AllUsersAllHosts,
        AllUsersCurrentHost, CurrentUserAllHosts, CurrentUserCurrentHost). Yalniz $PROFILE
        okunsaydi, bu profili profile.ps1'den cagiran bir kurulumda hicbir sey yenilenmezdi.
        Profil fonksiyonlari global: tanimli oldugu icin bu fonksiyonun icinden yuklemek yeterlidir.
    #>
    [CmdletBinding()]
    param()
    $global:KaanProfileLoaded = $false
    $profilePaths = @(@(
        foreach ($candidate in @($PROFILE.AllUsersAllHosts, $PROFILE.AllUsersCurrentHost, $PROFILE.CurrentUserAllHosts, $PROFILE.CurrentUserCurrentHost)) {
            if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { $candidate }
        }
    ) | Select-Object -Unique)
    if ($profilePaths.Count -eq 0) {
        $global:KaanProfileLoaded = $true
        Write-Host "  [!] Yuklenecek profil dosyasi bulunamadi: $PROFILE" -ForegroundColor Yellow
        return
    }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($profilePath in $profilePaths) {
        # Acilistaki gibi: hata veren bir dosya sonrakilerin (orn. bu profilin) yuklenmesini durdurmaz
        try { . $profilePath } catch { Write-Warning ("{0}: {1}" -f $profilePath, $_.Exception.Message) }
    }
    if (-not $global:KaanProfileLoaded) {
        # Okunan dosyalarin hicbiri bu profili icermiyor; bir sonraki yeniden yukleme de bunu bilmeli
        $global:KaanProfileLoaded = $true
        Write-Host "  [!] Profil dosyalari okundu ama hicbiri KaanProfile'i yuklemiyor." -ForegroundColor Yellow
        return
    }
    Write-Host ("  [OK] Profil yeniden yuklendi ({0} dosya, {1} ms)." -f $profilePaths.Count, $clock.ElapsedMilliseconds) -ForegroundColor Green
}

# -- UTF-8 Kodlama, Konsol Guvencesi & Komut Bulunamadi / Tire (-) Kancasi
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $global:OutputEncoding = [Console]::OutputEncoding

    # PowerShell Komut Bulunamadi Kancasi: Komut basindaki yanlis tireleri (-) soyup cagirir ve yazim hatalarini cozer
    $script:__kaanCmdNotFoundActive = $false
    $global:KaanProfilePrevCommandNotFound = $ExecutionContext.InvokeCommand.CommandNotFoundAction
    $ExecutionContext.InvokeCommand.CommandNotFoundAction = {
        param([string]$commandName, [System.Management.Automation.CommandLookupEventArgs]$commandLookupEventArgs)
        if ($script:__kaanCmdNotFoundActive) { return }
        if ([string]::IsNullOrWhiteSpace($commandName)) { return }
        $script:__kaanCmdNotFoundActive = $true
        try {
            $stripped = ($commandName -replace '^-+', '').Trim()
            if ([string]::IsNullOrWhiteSpace($stripped)) { return }

            $targets = [System.Collections.Generic.List[string]]::new()
            $targets.Add($stripped)
            $noDash = $stripped -replace '-', ''
            if ($noDash -ne $stripped) { $targets.Add($noDash) }

            # Turkce karakter normalizasyonu (Invariant Culture guvencesi: ı/i, ç/c, ş/s, ğ/g, ö/o, ü/u)
            $norm = $stripped.Replace('ı', 'i').Replace('İ', 'i').Replace('I', 'i').ToLowerInvariant()
            $norm = $norm.Replace('ç', 'c').Replace('ş', 's').Replace('ğ', 'g').Replace('ö', 'o').Replace('ü', 'u')
            if ($norm -ne $stripped) {
                $targets.Add($norm)
                $normNoDash = $norm -replace '-', ''
                if ($normNoDash -ne $norm) { $targets.Add($normNoDash) }
            } else {
                $normNoDash = $noDash
            }

            switch ($normNoDash) {
                'hizcapraz'      { $targets.Add('hiz-capraz'); $targets.Add('hizcapraz') }
                'speedtest'      { $targets.Add('speedtest'); $targets.Add('hiz-capraz') }
                'guncelle'       { $targets.Add('guncelle'); $targets.Add('güncelle') }
                'guncelletam'    { $targets.Add('guncelle-tam'); $targets.Add('guncelletam') }
                'guncellesistem' { $targets.Add('guncelle-sistem') }
                'oyunping'       { $targets.Add('pingzero'); $targets.Add('oyunping') }
                'pingzero'       { $targets.Add('pingzero'); $targets.Add('oyunping') }
                'dnstest'        { $targets.Add('dnstest'); $targets.Add('dns-test') }
                'dnsleak'        { $targets.Add('dnsleak'); $targets.Add('dnsleaktest') }
                'dnsleaktest'    { $targets.Add('dnsleaktest'); $targets.Add('dnsleak') }
            }

            foreach ($cand in $targets) {
                if ([string]::IsNullOrWhiteSpace($cand) -or [string]::Equals($cand, $commandName, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
                $cmd = Get-Command -Name $cand -ErrorAction SilentlyContinue
                if ($cmd) {
                    $commandLookupEventArgs.Command = $cmd
                    $commandLookupEventArgs.StopSearch = $true
                    return
                }
            }

            if ($global:KaanProfilePrevCommandNotFound) {
                try { & $global:KaanProfilePrevCommandNotFound $commandName $commandLookupEventArgs } catch { Write-Verbose ("Onceki CommandNotFoundAction isleyicisi atlandi: " + $_.Exception.Message) }
            }
        } finally {
            $script:__kaanCmdNotFoundActive = $false
        }
    }

    # Sık kullanılan komutlar icin karsilik gelen global takma adlar (Aliases)
    foreach ($pair in @(
        @('-hizcapraz', 'hiz-capraz'),
        @('hizcapraz', 'hiz-capraz'),
        @('-hiz-capraz', 'hiz-capraz'),
        @('-speedtest', 'speedtest'),
        @('speed-test', 'speedtest'),
        @('-speed-test', 'speedtest'),
        @('-guncelle', 'guncelle'),
        @('-güncelle', 'guncelle'),
        @('guncelletam', 'guncelle-tam'),
        @('-guncelletam', 'guncelle-tam'),
        @('-guncelle-tam', 'guncelle-tam'),
        @('-oyunping', 'oyunping'),
        @('oyun-ping', 'oyunping'),
        @('-oyun-ping', 'oyunping'),
        @('-pingzero', 'pingzero'),
        @('-dnstest', 'dnstest'),
        @('-dns-test', 'dnstest'),
        @('-dnsleak', 'dnsleak'),
        @('dns-leak', 'dnsleak'),
        @('-dns-leak', 'dnsleak')
    )) {
        try {
            Set-Alias -Name $pair[0] -Value $pair[1] -Scope Global -Force -Option AllScope -ErrorAction SilentlyContinue
        } catch { Write-Verbose ("KaanProfile takma ad atamasi ($($pair[0])) atlandi: " + $_.Exception.Message) }
    }
} catch { Write-KaanProfileTrace -Scope "Encoding" -Message "UTF-8 ve komut kancasi ayarlanamadi: $($_.Exception.Message)" }

# -- Web Indirmelerinde Terminal Donmasini Onle
$ProgressPreference = 'SilentlyContinue'

# -- Cakisan Eski PowerShell Alias'larini Temizle
# Yalniz Windows PowerShell 5.1'de vardir; PowerShell 7 bu alias'lari tanimlamaz. Kosulsuz
# Remove-Item, 7'de hicbir sey silmeden Alias: saglayicisini baslatip acilisa ~50 ms ekliyordu.
# gp (Get-ItemProperty) ve gl (Get-Location) yerlesik alias'lardir ve fonksiyondan once gelir: git
# kisayollari gp / gl hic calismaz, gp yazinca Get-ItemProperty -Path bekleyip dururdu. Ikisi de
# kaldirilir. Silme, cmdlet yerine motorun saglayici arayuzuyle yapilir: Remove-Item 5.1'de
# Microsoft.PowerShell.Management modulunu yukletir (taze surecte ~190 ms, olculdu), Remove-Alias
# 7'de Utility modulunu (~40 ms); InvokeProvider ikisini de yuklemeden ayni Alias: saglayicisini kullanir.
# ForEach-Object betigi cagiranin kapsaminda calisir: silme profilin (global) kapsaminda olur, dongu
# degiskeni de geride kalmaz.
$(if ($PSVersionTable.PSVersion.Major -le 5) { @('curl', 'wget', 'gp', 'gl') } else { @('gp', 'gl') }) | ForEach-Object {
    try {
        if ($ExecutionContext.InvokeProvider.Item.Exists("Alias:\$_", $true, $true)) {
            $ExecutionContext.InvokeProvider.Item.Remove("Alias:\$_", $false, $true, $true)
        }
    } catch { Write-KaanProfileTrace -Scope "Alias" -Message "Alias kaldirilamadi: $($_.Exception.Message)" }
}

#endregion

#region [2] PSReadLine & Smart Prediction
# ==============================================================================
#  [2] PSREADLINE & SMART PREDICTION
#  PSReadLine 2.0 (5.1) / 2.1+ / 2.2+ (7.2+) surumune gore tahmin, menu tamamlama ve tus atamalari. Yalniz ConsoleHost'ta ve modul zaten yukluyse.
# ==============================================================================

# -- PSReadLine Gelismis Hiz ve Akilli Tamamlama
# PERFORMANS: burada `Get-Command Set-PSReadLineOption` KULLANMA. Olculdu (taze
# surec): Get-Command 182,1 ms -- cunku komutu bulmak icin PSReadLine modulunu
# KESFEDIP YUKLEMEK zorunda kalir (Import-Module PSReadLine tek basina 181,4 ms).
# `Get-Module PSReadLine` ise 6,7 ms. Etkilesimli kabukta host PSReadLine'i zaten
# profilden ONCE yukledigi icin bu kontrol dogru cevabi verir; etkilesimsiz
# kabukta modul yoktur ve zaten PSReadLine ayarlarina ihtiyac da yoktur.
function global:Initialize-KaanProfileReadLine {
    <#
    .SYNOPSIS
        Satir ici gecmis tahmini, menu tamamlama ve gecmiste onek aramasini acar.
    .DESCRIPTION
        Tahmin PSReadLine 2.1 ile geldi; Windows PowerShell 5.1'in yerlesik 2.0'i
        -PredictionSource'u tanimaz. Eskiden tum ayarlar tek cagridaydi ve 5.1'de o cagri
        hata verip duzenleme kipini, zil ayarini ve tus atamalarini da dusuruyordu; bu yuzden
        her grup ayri uygulanir. Eklenti kaynaklari (HistoryAndPlugin) PowerShell 7.2 ve
        PSReadLine 2.2 ister; altinda yalniz gecmis kullanilir.
    .PARAMETER Module
        Yuklu PSReadLine modulu (Get-Module PSReadLine); yalniz Version okunur.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Module)

    try {
        Set-PSReadLineOption -EditMode Windows -BellStyle None
    } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "Duzenleme kipi uygulanamadi: $($_.Exception.Message)" }

    if ($Module.Version -ge [version]'2.1.0') {
        $psVersion = $PSVersionTable.PSVersion
        $pluginsSupported = ($psVersion.Major -gt 7 -or ($psVersion.Major -eq 7 -and $psVersion.Minor -ge 2)) -and $Module.Version -ge [version]'2.2.0'
        $source = if ($pluginsSupported) { 'HistoryAndPlugin' } else { 'History' }
        try {
            Set-PSReadLineOption -PredictionSource $source -PredictionViewStyle InlineView
        } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "Tahmin ayari uygulanamadi: $($_.Exception.Message)" }
    }

    try {
        # Tab ve Ctrl+Space secenekleri menu olarak acar; yukari/asagi ok yazilan onekle baslayan
        # gecmis satirlari arasinda gezer; F2 (PSReadLine 2.2+) satir ici / liste gorunumunu degistirir
        Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
        Set-PSReadLineKeyHandler -Chord 'Ctrl+Spacebar' -Function MenuComplete
        Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
        Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
        Set-PSReadLineKeyHandler -Chord 'Ctrl+z' -Function Undo
    } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "Tus atamalari uygulanamadi: $($_.Exception.Message)" }
}

# -- Ilk bos anda uygulanir
# Ayarlarin taze surecteki ilk uygulamasi ~65 ms surer (olculdu: PSReadLine'in ayar kodu o an
# derlenir) ve istemi o kadar geciktirirdi. PSReadLine, girdi 300 ms bos kalinca PowerShell.OnIdle
# uretir; ayarlar o ilk bos anda bir kez uygulanir. Istem gorundukten sonraki ilk 300 ms icinde
# yazilan tuslar kaybolmaz, yalniz varsayilan atamalarla islenir (Tab tamamlama, Yukari ok onceki
# satir). PSReadLine yuklu degilse (-Command, -File, VS Code, yonlendirilmis girdi) hicbir sey
# kaydedilmez; tur denetimi Get-Module'den ucuzdur ve modul yukletmez.
if ($Host.Name -eq 'ConsoleHost' -and ('Microsoft.PowerShell.PSConsoleReadLine' -as [type])) {
    $global:KaanProfileStartup = @{ ReadLineAppliedAt = $null }
    $kaanReadLineAction = {
        try {
            $readLineModule = Get-Module PSReadLine
            if ($readLineModule) {
                Initialize-KaanProfileReadLine -Module $readLineModule
                $global:KaanProfileStartup.ReadLineAppliedAt = [datetime]::Now
            }
        } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "Ertelenmis ayarlar uygulanamadi: $($_.Exception.Message)" }
    }
    # Gizli abonelik (-SupportEvent): Get-Job / Get-EventSubscriber listesine dusmez. reload-profile ilk
    # bos andan once calisirsa onceki kayit, eylem metninden taninip kaldirilir: tek abonelik kalir.
    Get-EventSubscriber -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.SourceIdentifier -eq 'PowerShell.OnIdle' -and $_.Action -and $_.Action.Command -eq $kaanReadLineAction.ToString() } |
        Unregister-Event -Force -ErrorAction SilentlyContinue
    Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -SupportEvent -Action $kaanReadLineAction
    $ExecutionContext.SessionState.PSVariable.Remove('kaanReadLineAction')
}

#endregion

#region [3] Terminal & Unix Aliases
# ==============================================================================
#  [3] TERMINAL & UNIX ALIASES
#  Dizin kisayollari, which / touch / grep / ll / la, Python venv ve git kisayollari.
# ==============================================================================

# -- Hizli Dizin Gecis Kisayollari
function global:..   { Set-Location .. }

function global:...  { Set-Location ../.. }

function global:~    { Set-Location $HOME }

# -- Unix Aliskanliklari (which / touch / grep / ll / la)
# Hepsi cagrildiginda calisir; acilista yalniz fonksiyon tanimi yapilir (soguk baslangica etkisi yok).
function global:Format-KaanProfileSize {
    [CmdletBinding()]
    param([Parameter(Position = 0, ValueFromPipeline = $true)][long]$Bytes)
    process {
        if ($Bytes -ge 1GB) { return ('{0:N1}G' -f ($Bytes / 1GB)) }
        if ($Bytes -ge 1MB) { return ('{0:N1}M' -f ($Bytes / 1MB)) }
        if ($Bytes -ge 1KB) { return ('{0:N1}K' -f ($Bytes / 1KB)) }
        return "${Bytes}B"
    }
}

function global:which {
    <#
    .SYNOPSIS
        Bir komutun nereden calistigini gosterir (Linux which). -a: tum eslesmeler, oncelik sirasiyla.
    #>
    [CmdletBinding()]
    param(
        # Boru hatti: 'git', 'node' | which. Tab: komut adlari.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromRemainingArguments = $true)]
        [ArgumentCompleter({
            param($commandName, $parameterName, $wordToComplete)
            # Get-Command'in jokeri kulture duyarli: tr-TR'de 'invoke-w' 'Invoke-WebRequest' ile eslesmez
            # ('i' -> 'I' donusumu 'İ' verir). Arama kisa sure InvariantCulture altinda yapilir; duz onek deseni
            # yuklenmemis modullerin komutlarini da bulur ([iI] gibi bir sinif bulmaz). Adinda joker karakteri
            # olan komutlar (?, %) onerilmez, eklenince joker gibi calisirdi.
            $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            try {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
                Get-Command -Name ([WildcardPattern]::Escape($wordToComplete) + '*') -ErrorAction Ignore | ForEach-Object { $_.Name } |
                    Where-Object { $_ -notmatch '[\*\?\[\]]' } | Sort-Object -Unique | Select-Object -First 100
            } finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
            }
        })]
        [object[]]$Name,
        [Alias('a')][switch]$All
    )
    process {
        # [object[]] ve duzlestirme: Windows PowerShell 5.1 "which a, b" listesini tek oge olarak
        # baglar; [string[]] onu "a b" diye birlestirirdi
        foreach ($commandName in @($Name | ForEach-Object { $_ } | ForEach-Object { [string]$_ })) {
            $found = @(Get-Command -Name $commandName -All:$All -ErrorAction SilentlyContinue)
            if (-not $All) { $found = @($found | Select-Object -First 1) }
            if ($found.Count -eq 0) {
                Write-Warning "'$commandName' bulunamadi."
                continue
            }
            foreach ($command in $found) {
                $location = switch ([string]$command.CommandType) {
                    'Application'    { $command.Source }
                    'ExternalScript' { $command.Source }
                    'Alias'          { "-> $($command.Definition)" }
                    default          { if ($command.Source) { $command.Source } else { '(profil / oturum)' } }
                }
                [pscustomobject]@{ Ad = $command.Name; Tur = [string]$command.CommandType; Konum = $location }
            }
        }
    }
}

function global:touch {
    <#
    .SYNOPSIS
        Dosya yoksa bos olarak olusturur; varsa (dosya ya da dizin) degistirilme zamanini simdi yapar.
    #>
    [CmdletBinding()]
    param(
        # Boru hatti: 'a.txt' | touch, Get-ChildItem *.log | touch (dosya nesnesinin tam yolu alinir)
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromRemainingArguments = $true)][object[]]$Path
    )
    process {
        # [object[]] ve duzlestirme: Windows PowerShell 5.1 "touch a, b" listesini tek oge olarak
        # baglar; [string[]] onu "a b" adli TEK bir dosyaya cevirirdi. Bir dosya/dizin nesnesinin
        # metni 5.1'de yalniz adidir; tam yolu kullanilir.
        foreach ($item in @($Path | ForEach-Object { $_ } | ForEach-Object { if ($_ -is [System.IO.FileSystemInfo]) { $_.FullName } else { [string]$_ } })) {
            # Ad aynen alinir: '[1]' gibi joker karakterler yeni bir dosyanin adinda gecebilir
            $provider = $null
            $drive = $null
            $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($item, [ref]$provider, [ref]$drive)
            if ($provider.Name -ne 'FileSystem') {
                # Ornegin HKLM:\ altinda yol, surecin calisma dizinine gore cozulur ve dosya baska yerde olusurdu
                Write-Warning "touch '$item': yalniz dosya sisteminde calisir (bulunulan konum: $($provider.Name))."
                continue
            }
            try {
                if ([System.IO.Directory]::Exists($fullPath)) {
                    [System.IO.Directory]::SetLastWriteTime($fullPath, [DateTime]::Now)
                } elseif ([System.IO.File]::Exists($fullPath)) {
                    [System.IO.File]::SetLastWriteTime($fullPath, [DateTime]::Now)
                } else {
                    [System.IO.File]::Create($fullPath).Dispose()
                }
            } catch {
                Write-Warning "touch '$item': $($_.Exception.Message)"
            }
        }
    }
}

function global:grep {
    <#
    .SYNOPSIS
        Metin arar (Linux grep): dosyalarda veya boru hattindan gelen ciktida.
    .DESCRIPTION
        grep gibi buyuk/kucuk harfe duyarlidir; -i duyarsiz, -v eslesmeyenler, -r alt dizinler,
        -F duz metin (desen degil). Ornek: grep TODO *.ps1 -r  |  Get-Process | grep -i chrome
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Pattern,
        [Parameter(Position = 1, ValueFromRemainingArguments = $true)][object[]]$Path,
        [Alias('i')][switch]$IgnoreCase,
        [Alias('v')][switch]$Invert,
        [Alias('r')][switch]$Recurse,
        [Alias('F')][switch]$Fixed,
        [Parameter(ValueFromPipeline = $true)]$InputObject
    )
    begin {
        $search = @{ Pattern = $Pattern; CaseSensitive = -not $IgnoreCase; NotMatch = [bool]$Invert; SimpleMatch = [bool]$Fixed }
        $objects = [System.Collections.Generic.List[object]]::new()
        $textPipe = $null
        $sawText = $false
        # Turkce Windows'ta buyuk/kucuk harf duyarsiz regex 'I'yi noktasiz 'i'ye katlar: -i ile
        # "info" "INFO"yu bulmazdi. Her adim degismez kulturle calisir ve kultur hemen geri konur;
        # boylece Ctrl+C ile kesilen bir akis kulturu degismis birakmaz.
        $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    }
    process {
        # Dosya verilmisse boru hatti eskisi gibi yok sayilir
        if ($null -eq $InputObject -or @($Path | Where-Object { $_ }).Count -gt 0) { return }
        if ($InputObject -is [string]) {
            # Metin satirlari geldikce eslestirilir: Get-Content log -Wait | grep hata her eslesmeyi
            # aninda gosterir (eskiden her sey end'de islendigi icin hic cikti vermezdi). Tek bir
            # Select-String surer; satir basina yeni bir komut baslatmak buyuk girdide yavas olurdu.
            $sawText = $true
            $previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            if ($IgnoreCase) { [System.Threading.Thread]::CurrentThread.CurrentCulture = $invariant }
            try {
                if ($null -eq $textPipe) {
                    $textPipe = { Select-String @search }.GetSteppablePipeline([System.Management.Automation.CommandOrigin]::Internal)
                    $textPipe.Begin($PSCmdlet)
                }
                $textPipe.Process($InputObject)
            } finally {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
            }
        } else {
            # Nesneler toplanir: Get-Process | grep chrome tek bir tablo olarak (basligiyla) aranir
            $objects.Add($InputObject)
        }
    }
    end {
        # Windows PowerShell 5.1 "grep x a, b" listesini tek oge olarak baglar; duzlestirilir
        $Path = @($Path | ForEach-Object { $_ } | ForEach-Object { [string]$_ } | Where-Object { $_ })
        if ($Path.Count -eq 0 -and $objects.Count -eq 0 -and -not $sawText) {
            Write-Warning "Kullanim: grep <desen> <dosya...>  veya  <komut> | grep <desen>"
            return
        }
        $previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        if ($IgnoreCase) { [System.Threading.Thread]::CurrentThread.CurrentCulture = $invariant }
        try {
            if ($null -ne $textPipe) { $textPipe.End() }
            if ($Path.Count -gt 0) {
                if ($Recurse) {
                    Get-ChildItem -Path $Path -Recurse -File -ErrorAction SilentlyContinue | Select-String @search
                } else {
                    Select-String -Path $Path @search
                }
            } elseif ($objects.Count -gt 0) {
                # Nesneler ekranda gorundukleri satirlara cevrilir: Get-Process | grep chrome satiri bulur
                $objects | Out-String -Stream | Select-String @search
            }
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
        }
    }
}

function global:ll {
    <#
    .SYNOPSIS
        Ayrintili, renkli dizin listesi (ls -l). -a: gizli ve sistem ogeleri de (la).
    .DESCRIPTION
        Ilk sutun Windows'un izin karsiligi olan ozniteliklerdir: d dizin, a arsiv,
        r salt okunur, h gizli, s sistem, l baglanti (junction / symlink).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)][string[]]$Path = @('.'),
        [Alias('a')][switch]$All
    )
    $executables = @('.exe', '.cmd', '.bat', '.ps1', '.msi', '.com')
    $dirCount = 0; $fileCount = 0; [long]$totalBytes = 0
    $items = @(Get-ChildItem -Path $Path -Force:$All -ErrorAction Stop)
    foreach ($item in ($items | Sort-Object { -not $_.PSIsContainer }, Name)) {
        $attributes = [System.IO.FileAttributes]$item.Attributes
        $name = if ($item.LinkType) { '{0} -> {1}' -f $item.Name, (@($item.Target) -join ', ') } else { $item.Name }
        $color = if ($attributes.HasFlag([System.IO.FileAttributes]::Hidden)) { 'DarkGray' }
            elseif ($item.LinkType) { 'Magenta' }
            elseif ($item.PSIsContainer) { 'Cyan' }
            elseif ($executables -contains $item.Extension.ToLowerInvariant()) { 'Green' }
            elseif ($attributes.HasFlag([System.IO.FileAttributes]::ReadOnly)) { 'Yellow' }
            else { 'Gray' }
        $size = if ($item.PSIsContainer) { '<DIR>' } else { Format-KaanProfileSize $item.Length }
        Write-Host ("  {0,-7} {1:yyyy-MM-dd HH:mm} {2,9}  " -f $item.Mode, $item.LastWriteTime, $size) -NoNewline -ForegroundColor DarkGray
        Write-Host $name -ForegroundColor $color
        if ($item.PSIsContainer) { $dirCount++ } else { $fileCount++; $totalBytes += $item.Length }
    }
    Write-Host ("  {0} dizin, {1} dosya, {2}" -f $dirCount, $fileCount, (Format-KaanProfileSize $totalBytes)) -ForegroundColor DarkCyan
}

function global:la { ll -All @args }

# Python venv Otomatik Aktiflestirici
function global:venv {
    [CmdletBinding()]
    param()
    $candidates = @('.\.venv\Scripts\Activate.ps1', '.\venv\Scripts\Activate.ps1', '.\env\Scripts\Activate.ps1')
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) { Write-Host "  [OK] Aktif: $p" -ForegroundColor Green; . $p; return }
    }
    Write-Host "  [!] .venv klasoru bulunamadi." -ForegroundColor Yellow
}

# Git Hizli Kisayollari
# Verilen argumanlar git'e aynen gider; argumansiz cagri eski varsayilani korur. Eskiden gco ve gcommit
# tek parametre aliyordu: 'gco -b yeni-dal' -b'yi atip 'yeni-dal'a geciyor, 'gcommit hata duzeltildi'
# yalniz 'hata' mesajiyla commit ediyordu; ga, gp, gl, gd, gb argumanlari yok sayiyordu.
function global:gs { git status -sb @args }

function global:ga { if ($args.Count -gt 0) { git add @args } else { git add -A } }

function global:gcommit { if ($args.Count -gt 0) { git commit -m ($args -join ' ') } else { git commit -m "update" } }

function global:gp { git push @args }

function global:gl { git log --oneline -n 10 @args }

function global:gd { git diff @args }

function global:gb { if ($args.Count -gt 0) { git branch @args } else { git branch -a } }

function global:gco { if ($args.Count -gt 0) { git checkout @args } else { git checkout main } }

function global:gundo { git reset --soft HEAD~1; Write-Host "  [OK] Son commit geri alindi (degisiklikler staged korundu)." -ForegroundColor Green }

#endregion

#region [4] System & Admin Tools
# ==============================================================================
#  [4] SYSTEM & ADMIN TOOLS
#  Guncelleme, surucu, otomatik kapatma, RAM / oyun modu, temizlik, durum, uptime, stealer avcisi, betik denetimi, admin / sudo / su / yukselt, winget otomatik guncelleme.
# ==============================================================================

# ==============================================================================
#  GUNCELLE: HIZLI WINGET VE EKOSISTEM GUNCELLEME
# ==============================================================================
function global:guncelle {
    <#
    .SYNOPSIS
        Akilli, dayanikli ve seffaf Winget/Sistem guncelleme motoru.
    .DESCRIPTION
        Kullanilabilir guncellemeleri onceden tarar, her paketi tek tek izole
        sekilde gunceller, indirilen veri miktarini (MB) ve arka plan kurulum
        durumunu konsola canli plaintext olarak yansitir. Kilitli veya hata veren
        paketlerde tum sureci durdurmaz, diger paketlere devam eder.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Position = 0)]
        [string]$Id,
        [string[]]$Exclude = @(),
        [switch]$Silent,
        [switch]$Auto,
        [switch]$IncludeUnknown,
        [switch]$Full,
        [switch]$DryRun,
        [switch]$Force,
        [switch]$ListOnly,
        [switch]$Kapat,
        [switch]$PassThru,
        [string]$Source,
        [switch]$RefreshSources,
        [switch]$SkipGitSync,
        [switch]$SkipModules,
        [ValidateRange(30, 900)]
        [int]$TimeoutSeconds = 180
    )

    $null = $Auto, $Kapat, $SkipGitSync, $TimeoutSeconds
    $effectiveDryRun = [bool]$DryRun -or [bool]$WhatIfPreference -or ($PSBoundParameters.ContainsKey('WhatIf') -and [bool]$PSBoundParameters['WhatIf'])

    if ($Full) {
        Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   [GUNCELLE-FULL] Tum Ekosistem Bilesenleri Guncelleniyor" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan

        # 1. Windows Defender Imza Guncellemesi
        if (Get-Command Update-MpSignature -ErrorAction SilentlyContinue) {
            Write-Host "  -> Microsoft Defender antivirüs imzalari guncelleniyor..." -ForegroundColor Yellow
            if (-not $effectiveDryRun -and -not $ListOnly) {
                try { Update-MpSignature -ErrorAction SilentlyContinue; Write-Host "     [OK] Defender imzalari guncellendi." -ForegroundColor Green }
                catch { Write-Host "     [!] Defender guncellemesi atlandi: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 2. Scoop Paketleri
        $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($scoopCmd) {
            Write-Host "  -> Scoop paketleri taranip guncelleniyor..." -ForegroundColor Yellow
            if (-not $effectiveDryRun -and -not $ListOnly) {
                try { & $scoopCmd update *; Write-Host "     [OK] Scoop paketleri tamamlandi." -ForegroundColor Green }
                catch { Write-Host "     [!] Scoop guncellemesi basarisiz: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 3. Chocolatey Paketleri
        $chocoCmd = Get-Command choco.exe, choco -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($chocoCmd) {
            Write-Host "  -> Chocolatey paketleri taranip guncelleniyor..." -ForegroundColor Yellow
            if (-not $effectiveDryRun -and -not $ListOnly) {
                try { & $chocoCmd upgrade all -y; Write-Host "     [OK] Chocolatey paketleri tamamlandi." -ForegroundColor Green }
                catch { Write-Host "     [!] Chocolatey guncellemesi basarisiz: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 4. CLI Araclari (npm, pip, uv, gh, pnpm, bun)
        if (-not $SkipModules -and -not $ListOnly -and (Get-Command -Name 'cliguncelle' -CommandType Function -ErrorAction SilentlyContinue)) {
            Write-Host "  -> Gelistirici CLI araclari (cliguncelle) denetleniyor..." -ForegroundColor Yellow
            try { cliguncelle -DryRun:$effectiveDryRun | Out-Null }
            catch { Write-Host "     [!] cliguncelle adimi atlandi: $($_.Exception.Message)" -ForegroundColor DarkGray }
        }
    }

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Write-Host "  [!] UYARI: Mevcut PowerShell oturumu Yonetici (Administrator) yetkilerine sahip degil." -ForegroundColor Yellow
        Write-Host "      UAC / Yonetici izni gerektiren paketler arka planda takilabilir veya basarisiz olabilir." -ForegroundColor DarkYellow
        Write-Host "      Tavsiye: Yonetici olarak calistirmak icin terminale 'yukselt guncelle' yazabilirsiniz.`n" -ForegroundColor DarkGray
    }

    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host "  [!] winget.exe bulunamadi. App Installer'i Microsoft Store'dan guncelleyin." -ForegroundColor Red
        return $false
    }
    $wingetExe = if (-not [string]::IsNullOrWhiteSpace([string]$winget.Source)) { [string]$winget.Source } else { [string]$winget.Name }

    if ($RefreshSources -and -not $effectiveDryRun) {
        try { $null = & $wingetExe source update 2>&1 } catch { $null = $_ }
    }

    Write-Host "`n  [GUNCELLE] Winget paketleri taranıyor..." -ForegroundColor Cyan
    $scanArgs = @('upgrade', '--locale', 'en-US', '--accept-source-agreements', '--accept-package-agreements')
    if ($IncludeUnknown) { $scanArgs += '--include-unknown' }
    if (-not [string]::IsNullOrWhiteSpace($Source)) { $scanArgs += @('--source', $Source) }

    $scanOutput = & $wingetExe @scanArgs 2>&1
    $lines = $scanOutput -split "`r?`n"
    $sepIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^-{20,}') { $sepIdx = $i; break }
    }

    $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
    if ($sepIdx -gt 0) {
        $header = $lines[$sepIdx - 1]
        if ($header -match '^(?<NameCol>Name\s+)(?<IdCol>Id\s+)(?<VerCol>Version\s+)(?<AvailCol>Available\s*)') {
            $nameWidth = $Matches['NameCol'].Length
            $idWidth = $Matches['IdCol'].Length
            $verWidth = $Matches['VerCol'].Length
            $rowPattern = "^(?<Name>.{0,$nameWidth})(?<Id>.{0,$idWidth})(?<Ver>.{0,$verWidth})(?<Avail>.*)$"
            for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '^\d+\s+upgrades available' -or $line -match '^\d+\s+package\(s\)') { break }
                if ($line -match $rowPattern) {
                    $pName = $Matches['Name'].Trim()
                    $packageId = $Matches['Id'].Trim()
                    $pVer = $Matches['Ver'].Trim()
                    $pAvail = ($Matches['Avail'].Trim() -split '\s{2,}')[0].Trim()

                    if (-not [string]::IsNullOrWhiteSpace($packageId) -and $packageId -ne 'Id') {
                        $packages.Add([PSCustomObject]@{
                            Name      = $pName
                            Id        = $packageId
                            Current   = $pVer
                            Available = $pAvail
                        })
                    }
                }
            }
        } else {
            # Yedek Regex Ayristirici (Kolon genislikleri yerine token bazli regex esleme)
            for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '^\d+\s+upgrades available' -or $line -match '^\d+\s+package\(s\)') { break }
                if ($line -cmatch '^\s*(?<Name>.+?)\s{2,}(?<Id>[A-Za-z0-9_\-\.\\]+)\s{2,}(?<Ver>\S+)\s{2,}(?<Avail>\S+)') {
                    $pName = $Matches['Name'].Trim()
                    $packageId = $Matches['Id'].Trim()
                    $pVer = $Matches['Ver'].Trim()
                    $pAvail = $Matches['Avail'].Trim()
                    if (-not [string]::IsNullOrWhiteSpace($packageId) -and $packageId -ne 'Id') {
                        $packages.Add([PSCustomObject]@{
                            Name      = $pName
                            Id        = $packageId
                            Current   = $pVer
                            Available = $pAvail
                        })
                    }
                }
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($Id)) {
        # @(...) ZORUNLU: Where-Object hicbir sey dondurmezse sonuc $null olur ve
        # List[PSCustomObject]::new($null) "Value cannot be null (Parameter
        # 'collection')" ile PATLAR. Olculdu: eslesmeyen bir -Id ile `guncelle`
        # istisna firlatiyordu. @() bos diziyi garanti eder.
        # CultureInvariant: tr-TR'de -like 'I'yi noktasiz 'ı'ya katlar; 'irfanview' IrfanView'i bulamiyordu.
        $idPattern = [System.Management.Automation.WildcardPattern]::new("*$Id*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
        $eslesen = @($packages | Where-Object { $idPattern.IsMatch([string]$_.Id) -or $idPattern.IsMatch([string]$_.Name) })
        $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($e in $eslesen) { $packages.Add($e) | Out-Null }
        if ($packages.Count -eq 0) {
            Write-Host ("  [!] '{0}' ile eslesen guncellenebilir paket bulunamadi." -f $Id) -ForegroundColor Yellow
            return $true
        }
    }

    if ($Exclude -and $Exclude.Count -gt 0 -and $packages.Count -gt 0) {
        $excludePatterns = @(foreach ($ex in $Exclude) {
            if (-not [string]::IsNullOrWhiteSpace($ex)) {
                [System.Management.Automation.WildcardPattern]::new("*$($ex.Trim())*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
            }
        })
        if ($excludePatterns.Count -gt 0) {
            $kept = [System.Collections.Generic.List[PSCustomObject]]::new()
            foreach ($pkgCand in $packages) {
                $isExcluded = $false
                foreach ($ep in $excludePatterns) {
                    if ($ep.IsMatch([string]$pkgCand.Id) -or $ep.IsMatch([string]$pkgCand.Name)) { $isExcluded = $true; break }
                }
                if (-not $isExcluded) { $kept.Add($pkgCand) | Out-Null }
            }
            $packages = $kept
        }
    }

    if ($packages.Count -eq 0) {
        Write-Host "  [OK] Guncellenecek yeni paket bulunamadi. Tum programlar guncel!" -ForegroundColor Green
        return $true
    }

    Write-Host ("  Bulunan guncellenebilir paket sayisi: {0}`n" -f $packages.Count) -ForegroundColor Yellow
    foreach ($p in $packages) {
        Write-Host ("   * {0,-35} [{1}] : {2} -> {3}" -f $(if ($p.Name.Length -gt 35) { $p.Name.Substring(0,32) + "..." } else { $p.Name }), $p.Id, $p.Current, $p.Available) -ForegroundColor Gray
    }
    Write-Host ""

    if ($effectiveDryRun -or $ListOnly) {
        Write-Host "  [DryRun] Tarama tamamlandi, kurulum yapilmadi." -ForegroundColor DarkYellow
        if ($PassThru) { return $packages.ToArray() }
        return $true
    }

    $successCount = 0
    $failCount = 0
    $totalDownloadedMB = [double]0.0
    $results = [System.Collections.Generic.List[PSCustomObject]]::new()

    $pkgIndex = 0
    foreach ($pkg in $packages) {
        $pkgIndex++
        Write-Host ("  [{0}/{1}] Guncelleniyor: {2} ({3} -> {4})..." -f $pkgIndex, $packages.Count, $pkg.Name, $pkg.Current, $pkg.Available) -ForegroundColor Cyan

        $upArgs = @('upgrade', '--id', $pkg.Id, '--exact', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
        if ($Silent) { $upArgs += '--silent' }
        if ($Force) { $upArgs += '--force' }
        if (-not [string]::IsNullOrWhiteSpace($Source)) { $upArgs += @('--source', $Source) }

        $downloadMB = [double]0.0
        $rawOutput = [System.Collections.Generic.List[string]]::new()

        $pinfo = New-Object System.Diagnostics.ProcessStartInfo
        $pinfo.FileName = $wingetExe
        # ProcessStartInfo.ArgumentList .NET Framework 4.x'te (PS 5.1) YOKTUR, bu
        # yuzden dize kurulur; bosluk iceren her arguman tirnaklanmak ZORUNDADIR,
        # yoksa winget onu iki ayri arguman sanar.
        $pinfo.Arguments = (($upArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' ')
        $pinfo.RedirectStandardOutput = $true
        $pinfo.RedirectStandardError = $true
        $pinfo.UseShellExecute = $false
        $pinfo.CreateNoWindow = $true
        $pinfo.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)

        $proc = [System.Diagnostics.Process]::Start($pinfo)
        # StandardError YONLENDIRILDI ama okunmuyordu: stderr boru tamponu (~4 KB)
        # dolarsa cocuk surec yazarken SONSUZA KADAR BLOKLANIR ve dongu asla
        # bitmez. Async okuma ile stderr surekli bosaltilir. (Ham PowerShell
        # scriptblock'unu ThreadPool geri cagrisina vermek SURECI OLDURUR;
        # bu yuzden saf .NET async G/C kullaniliyor.)
        try {
        $errTask = $proc.StandardError.ReadToEndAsync()
        # Akis bitene kadar okunur: ReadLine satir gelene dek bekler, akis sonunda $null doner. Eskiden
        # 'while (-not HasExited)' donuyordu; stdout kapanip surec henuz cikmadiginda ReadLine hemen
        # $null donuyor ve dongu bir cekirdegi %100 mesgul ediyordu.
        while ($null -ne ($line = $proc.StandardOutput.ReadLine())) {
            if ($line) {
                $rawOutput.Add($line)
                if ($line -match '(\d+(?:\.\d+)?)\s*(MB|KB|GB)') {
                    $val = [double]$Matches[1]
                    $unit = $Matches[2].ToUpperInvariant()
                    $mb = switch ($unit) {
                        'KB' { $val / 1024.0 }
                        'GB' { $val * 1024.0 }
                        default { $val }
                    }
                    if ($mb -gt $downloadMB) { $downloadMB = [Math]::Round($mb, 2) }
                }
            }
        }
        $proc.WaitForExit()
        $rest = $proc.StandardOutput.ReadToEnd()
        if ($rest) { $rawOutput.Add($rest) }
        $errText = try { $errTask.GetAwaiter().GetResult() } catch { '' }
        if ($errText) { $rawOutput.Add($errText) }
        $code = $proc.ExitCode
        $fullLog = $rawOutput -join "`n"
        } finally { if ($proc) { $proc.Dispose() } }

        $isSuccess = $code -in @(0, 3010)
        $reason = "Basarili"
        if (-not $isSuccess) {
            if ($fullLog -match '1618' -or $fullLog -match 'another installation') {
                $reason = "Baska bir kurulum suruyor (Kod 1618)"
            } elseif ($fullLog -match 'running' -or $fullLog -match 'close' -or $fullLog -match 'calisiyor') {
                $reason = "Uygulama arka planda calisiyor (Kapatilmali)"
            } elseif ($fullLog -match 'hash' -or $fullLog -match 'checksum') {
                $reason = "Indirme karmasi (Hash) uyusmazligi"
            } elseif ($fullLog -match 'pinned' -or $fullLog -match 'sabitlenmis') {
                $reason = "Paket sabitlenmis (Pinned)"
            } else {
                $reason = "Kurulum hatasi (Cikis kodu: $code)"
            }
        }

        if ($isSuccess) {
            $successCount++
            $totalDownloadedMB += $downloadMB
            $statusText = if ($downloadMB -gt 0) { "Kuruldu [OK] | Indirilen: {0:N1} MB" -f $downloadMB } else { "Kuruldu [OK]" }
            Write-Host ("     -> {0}" -f $statusText) -ForegroundColor Green
        } else {
            $failCount++
            Write-Host ("     -> [ATLANDI/HATA] {0}" -f $reason) -ForegroundColor Yellow
        }

        $results.Add([PSCustomObject]@{
            Name       = $pkg.Name
            Id         = $pkg.Id
            Current    = $pkg.Current
            Available  = $pkg.Available
            Status     = $(if ($isSuccess) { 'Basarili' } else { 'Basarisiz' })
            SizeMB     = $downloadMB
            Note       = $reason
        })
    }

    # ==============================================================================
    #  PLAINTEXT OZET RAPORU
    # ==============================================================================
    Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   KAANUTIL RESILIENT OMNI-UPDATER - GUNCELLEME RAPORU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   Toplam Taranan Paket : {0}" -f $packages.Count) -ForegroundColor White
    Write-Host ("   Basariyla Kurulan    : {0}" -f $successCount) -ForegroundColor Green
    Write-Host ("   Basarisiz / Atlanan  : {0}" -f $failCount) -ForegroundColor $(if ($failCount -gt 0) { [ConsoleColor]::Yellow } else { [ConsoleColor]::DarkGray })
    Write-Host ("   Toplam Indirilen Veri: {0:N2} MB" -f $totalDownloadedMB) -ForegroundColor Cyan
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    foreach ($r in $results) {
        $color = if ($r.Status -eq 'Basarili') { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow }
        $sizeStr = if ($r.SizeMB -gt 0) { "{0,7:N1} MB" -f $r.SizeMB } else { "      -  " }
        Write-Host ("   [{0,-9}] {1,-30} | {2} | {3}" -f $r.Status, $(if ($r.Name.Length -gt 30) { $r.Name.Substring(0,27) + "..." } else { $r.Name }), $sizeStr, $r.Note) -ForegroundColor $color
    }
    Write-Host "  ==========================================================================`n" -ForegroundColor Cyan

    return ($failCount -eq 0)
}

function global:güncelle        { guncelle @args }

function global:guncelle-tam    { guncelle -Full @args }

function global:guncelle-sistem { guncelle -Full -IncludeUnknown @args }

# ==============================================================================
#  SURUCU (DRIVER) GUNCELLEME VE DONANIM DENETIMI
# ==============================================================================

function global:driverguncelle {
    <#
    .SYNOPSIS
        Eksik veya sorunlu suruculeri bulur ve onarir (scripts\driverguncelle.ps1'e devreder).
    .DESCRIPTION
        Ayri bir kopya tasimaz: KaanUtil klasorundeki scripts\driverguncelle.ps1 calistirilir.
        Ag testi, yerel Drivers deposu, DriverManager ve yukseltme (UAC) orada yonetilir;
        PSGallery'den modul kurulmaz. -Install verilmezse hicbir sey degismez, yalnizca plan gosterilir.
        Ayrintilar: Get-Help <KaanUtil>\scripts\driverguncelle.ps1 -Full
    .PARAMETER Install
        Plani uygular (yonetici gerekir; degilse komut yukseltilmis pencerede yeniden acilir).
    .PARAMETER ListOnly
        Eski ad: yalnizca plan. Artik varsayilan davranistir; -Install ile birlikte verilirse -Install yok sayilir.
    #>
    [CmdletBinding()]
    param(
        [switch]$Install,
        [switch]$AutoReboot,
        [switch]$Offline,
        [switch]$ListAll,
        [switch]$Advanced,
        [string]$DriversPath,
        [switch]$DryRun,
        [switch]$ListOnly
    )

    $root = Get-KaanProfileRoot
    $repairScript = if ($root) { Join-Path $root 'scripts\driverguncelle.ps1' } else { $null }
    if (-not $repairScript -or -not (Test-Path -LiteralPath $repairScript -PathType Leaf)) {
        Write-Host "  [HATA] scripts\driverguncelle.ps1 bulunamadi. KaanUtil klasorunu `$env:KAANUTIL_HOME ile belirtin." -ForegroundColor Red
        return
    }
    $forward = @{}
    foreach ($name in $PSBoundParameters.Keys) {
        if ($name -ne 'ListOnly') { $forward[$name] = $PSBoundParameters[$name] }
    }
    if ($ListOnly) { $forward.Remove('Install') }
    & $repairScript @forward
}

function global:driver-guncelle { driverguncelle @args }

function global:driver-eksik {
    <#
    .SYNOPSIS
        Durumu 'OK' olmayan, eksik veya arizali PnP aygitlarini listeler.
    #>
    [CmdletBinding()]
    param([switch]$Detailed)

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DRIVER EKSIK] Eksik veya Sorunlu PnP Aygitlari (Status != OK)" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $devices = @(Get-PnpDevice | Where-Object { $_.Status -ne "OK" })
    if ($devices.Count -eq 0) {
        Write-Host "  [OK] Tum PnP aygitlar saglikli durumda (Eksik surucu yok)." -ForegroundColor Green
        return
    }

    if ($Detailed) {
        $devices | Select-Object Status, Class, FriendlyName, InstanceId | Format-List
    } else {
        $devices | Format-Table Status, Class, FriendlyName, InstanceId -AutoSize
        Write-Host "  (Daha detayli aygit listesi icin: driver-eksik -Detailed)" -ForegroundColor DarkGray
    }
}

function global:driver-liste {
    <#
    .SYNOPSIS
        Windows tarafindan taninan imzali suruculeri listeler.
    #>
    [CmdletBinding()]
    param([string]$Filter)

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DRIVER LISTE] Windows Imzali Suruculer (Win32_PnPSignedDriver)" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $query = Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceName }
    if ($Filter) {
        $query = $query | Where-Object { ($null -ne $_.DeviceName -and $_.DeviceName.ToLowerInvariant().Contains($Filter.ToLowerInvariant())) -or ($null -ne $_.Manufacturer -and $_.Manufacturer.ToLowerInvariant().Contains($Filter.ToLowerInvariant())) }
    }
    $query | Select-Object DeviceName, DriverVersion, Manufacturer | Sort-Object DeviceName | Format-Table -AutoSize
}

function global:drivermanager {
    <#
    .SYNOPSIS
        KaanUtil Driver Manager: Windows donanim ve surucu analiz, onarim ve guncelleme aracini calistirir.
    .EXAMPLE
        drivermanager
        drivermanager -Mode Scan
        drivermanager -Mode DryRun
        drivermanager -Mode Update
        drivermanager -Mode Repair
        drivermanager -Mode Report -ExportJson -ExportHtml
    #>
    $root = Get-KaanProfileRoot
    $dmPath = if ($root) { Join-Path $root "tools\DriverManager.ps1" } else { $null }
    if (-not $dmPath -or -not (Test-Path -LiteralPath $dmPath -PathType Leaf)) {
        $candidates = @(
            "$env:USERPROFILE\Desktop\KaanUtil\tools\DriverManager.ps1",
            ".\tools\DriverManager.ps1",
            "..\tools\DriverManager.ps1"
        )
        foreach ($c in $candidates) {
            if (Test-Path -LiteralPath $c -PathType Leaf) { $dmPath = (Resolve-Path -LiteralPath $c).Path; break }
        }
    }

    if (-not $dmPath -or -not (Test-Path -LiteralPath $dmPath -PathType Leaf)) {
        Write-Host "  [HATA] tools\DriverManager.ps1 bulunamadi." -ForegroundColor Red
        return
    }

    if ($args.Count -gt 0) {
        & $dmPath @args
    } else {
        & $dmPath -Mode Menu
    }
}

function global:driver-manager { drivermanager @args }

function global:drivermgr { drivermanager @args }

# OTOKAPAT: Zaman Ayarli Guvenli Kapatma (Orn: otokapat 2 dk, otokapat 45m, otokapat 23:30)
function global:otokapat {
    <#
    .SYNOPSIS
        Bilgisayari belirtilen sure veya tam saatte guvenle kapatir (Orn: otokapat 2 dk, 45m, 23:30).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
        [string[]]$SureInput
    )

    $sureStr = if ($SureInput -and $SureInput.Count -gt 0) { ($SureInput -join " ").Trim() } else { "" }
    if ([string]::IsNullOrWhiteSpace($sureStr)) {
        Write-Host ""
        Write-Host "  [OTOKAPAT] Kapatma suresi girin (Orn: 2 dk, 45m, 1.5 saat, 23:30)" -ForegroundColor Yellow
        $sureStr = Read-Host "  Sure [Varsayilan: 30 dakika]"
        if ([string]::IsNullOrWhiteSpace($sureStr)) { $sureStr = "30m" }
    }

    $dakika = 0
    # ToLowerInvariant ZORUNLU: tr-TR'de "DAKIKA".ToLower() -> "dakıka" (noktasiz i)
    # ve "30MIN" -> "30mın" olur; asagidaki desenler ("dakika", "min") artik
    # eslesmez ve sure sessizce 30 dakika varsayilanina duser.
    $sureStrClean = $sureStr.Trim().ToLowerInvariant()

    if ($sureStrClean -match "^(\d{1,2}):(\d{2})$") {
        $hedefSaat = [int]$Matches[1]
        $hedefDakika = [int]$Matches[2]
        if ($hedefSaat -gt 23 -or $hedefDakika -gt 59) {
            Write-Host "  [!] Gecersiz saat formati: $sureStr (00:00 - 23:59 arasi giriniz)" -ForegroundColor Red
            return
        }
        $simdi = Get-Date
        $hedefTarih = Get-Date -Hour $hedefSaat -Minute $hedefDakika -Second 0
        if ($hedefTarih -le $simdi) { $hedefTarih = $hedefTarih.AddDays(1) }
        $fark = $hedefTarih - $simdi
        $dakika = [math]::Max(1, [int][math]::Round($fark.TotalMinutes))
    }
    elseif ($sureStrClean -match "(\d+)\s*(?:saat|sa|s|h)\s*(\d+)\s*(?:dakika|dak|dk|d|m|min)?") {
        $dakika = ([int]$Matches[1] * 60) + [int]$Matches[2]
    }
    elseif ($sureStrClean -match "^([\d\.,]+)\s*(?:saat|sa|s|h|hour|hours)$") {
        $saatSayi = [double]($Matches[1] -replace ",", ".")
        $dakika = [int][math]::Round($saatSayi * 60)
    }
    elseif ($sureStrClean -match "^(\d+)\s*(?:dakika|dak|dk|d|m|min)?$") {
        $dakika = [int]$Matches[1]
    }
    else {
        Write-Host "  [!] Sure formati anlasilamadi ($sureStr), varsayilan 30 dakika uygulaniyor." -ForegroundColor DarkYellow
        $dakika = 30
    }

    if ($dakika -le 0) { $dakika = 30 }
    $toplamSaniye = $dakika * 60
    $kapanisZamani = (Get-Date).AddMinutes($dakika)

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host "   [OTOKAPAT] SISTEM ZAMAN AYARLI GUVENLI KAPATMA" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host ("  Girilen Sure   : {0}" -f $sureStr) -ForegroundColor Gray
    Write-Host ("  Kapanis Zamani : {0} ({1} dakika sonra)" -f $kapanisZamani.ToString('HH:mm:ss'), $dakika) -ForegroundColor Yellow
    Write-Host "  Iptal Etmek Icin: 'iptalkapat' yazin." -ForegroundColor DarkGray

    $global:LASTEXITCODE = 0
    shutdown.exe /s /t $toplamSaniye /c "KaanUtil Otokapat: Bilgisayariniz kapatilacaktir."
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] Kapatma zamanlayicisi aktiflestirildi!" -ForegroundColor Green
    } else {
        Write-Host "  [!] Kapatma zamanlayicisi baslatilamadi (Hata kodu: $LASTEXITCODE)." -ForegroundColor Red
    }
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host ""
}

function global:iptalkapat {
    <#
    .SYNOPSIS
        Aktif otokapat zamanlayicisini iptal eder.
    #>
    [CmdletBinding()]
    param()
    shutdown.exe /a 2>$null
    Write-Host "  [OK] Kapatma zamanlayicisi iptal edildi." -ForegroundColor Green
}

# RAM TEMIZLE: Standby RAM ve Bellek Calisma Kumesini Bosaltir (Stutter Onleyici)
function global:ramtemizle {
    <#
    .SYNOPSIS
        Windows'un bekleme (Standby) listesini bosaltir: oyunlarda bellek tukenmesinden gelen takilmalara karsi. Yonetici ister.
    .DESCRIPTION
        Bekleme listesi NtSetSystemInformation(SystemMemoryListInformation = 80, MemoryPurgeStandbyList = 4)
        ile bosaltilir; RAMMap ve ISLC (Intelligent Standby List Cleaner) ayni yolu kullanir ve cekirdek
        surucusu gerekmez, yalniz SeProfileSingleProcessPrivilege (yonetici).
        Onceki surum yalniz EmptyWorkingSet cagiriyordu ve "Standby RAM bosaltildi" diyordu: EmptyWorkingSet
        bekleme listesini bosaltmaz, tersine sureclerin sayfalarini ONA iter. Oyunun kendi sayfalarini da
        atar; oyun hemen ardindan sayfa hatalariyla geri yukler. Bu yuzden calisma setleri artik yalniz
        -WorkingSet ile kirpilir.
    .PARAMETER WorkingSet
        Ek olarak sureclerin calisma setlerini de kirpar (eski davranis). Oyun calisirken onerilmez.
    .PARAMETER DryRun
        Hicbir seyi degistirmeden yapilacaklari ve bos RAM'i gosterir.
    .PARAMETER PassThru
        Bekleme listesi bosaltildiysa $true, bosaltilamadiysa $false dondurur (gameboost kullanir).
    .EXAMPLE
        yukselt ramtemizle
    #>
    [CmdletBinding()]
    param(
        [switch]$WorkingSet,
        [switch]$DryRun,
        [switch]$PassThru
    )
    $forwarded = @(if ($WorkingSet) { '-WorkingSet' }; if ($DryRun) { '-DryRun' })
    if (-not (Test-KaanProfileElevated -Command 'ramtemizle' -Arguments $forwarded)) {
        if ($PassThru) { return $false }
        return
    }

    $readFreeGb = {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($os) { [math]::Round($os.FreePhysicalMemory / 1MB, 2) } else { $null }
    }
    Write-Host ""
    $freeBefore = & $readFreeGb
    if ($DryRun) {
        Write-Host "  [DryRun] Bekleme (Standby) listesi bosaltilacak$(if ($WorkingSet) { ' ve surec calisma setleri kirpilacak' }); hicbir sey degistirilmedi." -ForegroundColor Cyan
        if ($null -ne $freeBefore) { Write-Host ("  Bos RAM simdi: {0} GB" -f $freeBefore) -ForegroundColor Gray }
        Write-Host ""
        return
    }

    if (-not ('KaanProfileMemoryList' -as [type])) {
        try {
            # 13 = SE_PROF_SINGLE_PROCESS_PRIVILEGE. RtlAdjustPrivilege yalniz bu surecin belirtecindeki ayricaligi
            # etkinlestirir; belirtecte yoksa (yonetici degil) STATUS_PRIVILEGE_NOT_HELD doner, hicbir sey yapilmaz.
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class KaanProfileMemoryList {
    [DllImport("ntdll.dll")] private static extern int RtlAdjustPrivilege(int privilege, bool enable, bool currentThread, out bool wasEnabled);
    [DllImport("ntdll.dll")] private static extern int NtSetSystemInformation(int informationClass, ref int information, int length);
    [DllImport("psapi.dll", SetLastError = true)] public static extern bool EmptyWorkingSet(IntPtr process);
    public static int PurgeStandbyList() {
        bool wasEnabled;
        int status = RtlAdjustPrivilege(13, true, false, out wasEnabled);
        if (status != 0) { return status; }
        int command = 4;
        return NtSetSystemInformation(80, ref command, sizeof(int));
    }
}
'@
        } catch {
            Write-Host "  [HATA] Bellek arayuzu yuklenemedi: $($_.Exception.Message)" -ForegroundColor Red
            return
        }
    }

    [System.GC]::Collect()
    $status = [KaanProfileMemoryList]::PurgeStandbyList()
    if ($status -eq 0) {
        Write-Host "  [OK] Bekleme (Standby) listesi bosaltildi." -ForegroundColor Green
    } else {
        # 0xC0000061 STATUS_PRIVILEGE_NOT_HELD: belirtecte SeProfileSingleProcessPrivilege yok
        Write-Host ("  [!] Bekleme listesi bosaltilamadi (NTSTATUS 0x{0:X8})." -f $status) -ForegroundColor Yellow
        Write-KaanProfileTrace -Scope "MemPurge" -Message ("NtSetSystemInformation(MemoryPurgeStandbyList) 0x{0:X8} dondu." -f $status)
    }

    if ($WorkingSet) {
        # Korumali sureclerde .Handle erisimi "Access is denied" firlatir; beklenen bir durumdur ve sayilir
        $trimmed = 0
        $skipped = 0
        $excludedNames = @('System', 'Registry', 'smss', 'csrss', 'wininit', 'services', 'lsass', 'dwm', 'explorer')
        foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) {
            try {
                if ($proc.Id -gt 4 -and $proc.ProcessName -notin $excludedNames -and -not $proc.HasExited -and [KaanProfileMemoryList]::EmptyWorkingSet($proc.Handle)) {
                    $trimmed++
                } else {
                    $skipped++
                }
            } catch {
                $skipped++
            } finally {
                $proc.Dispose()
            }
        }
        Write-Host ("  [OK] Calisma setleri kirpildi: {0} surec ({1} atlandi: korumali ya da sonlanmis)." -f $trimmed, $skipped) -ForegroundColor Green
    }

    $freeAfter = & $readFreeGb
    if ($null -ne $freeBefore -and $null -ne $freeAfter) {
        Write-Host ("  Bos RAM: {0} GB -> {1} GB ({2:+0.00;-0.00;0} GB)" -f $freeBefore, $freeAfter, ($freeAfter - $freeBefore)) -ForegroundColor Cyan
    }
    Write-Host ""
    if ($PassThru) { return ($status -eq 0) }
}

function global:ram       { ramtemizle }

function global:Get-KaanProfileActivePowerScheme {
    <#
    .SYNOPSIS
        Etkin guc planinin GUID'i (powercfg /getactivescheme), okunamazsa $null.
    #>
    [CmdletBinding()]
    param()
    $line = [string](powercfg.exe /getactivescheme 2>$null | Select-Object -First 1)
    if ($line -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { return $Matches[1].ToLowerInvariant() }
    return $null
}

function global:gameboost {
    <#
    .SYNOPSIS
        Oyun modu: Yuksek Performans guc plani, bekleme (Standby) RAM temizligi ve DNS onbellegi. -Undo onceki plana doner.
    .DESCRIPTION
        Onceki surum 8c5e7fda...'yi "Ultimate Performance" diye bildiriyordu (o GUID Yuksek Performans'tir) ve o
        basarisiz olunca 381b4222...'ye, yani DENGELI plana geciyor, buna "Yuksek Performans" diyordu; oyun modu
        sistemi Dengeli'ye dusuruyordu. Degisikligin geri donusu da yoktu.
        Simdi: ilk calistirmadaki plan %LOCALAPPDATA%\KaanUtil\gameboost-guc-plani.txt'ye yazilir (sonraki
        calistirmalar onu ezmez) ve 'gameboost -Undo' (oyunmodu-kapat) o plana doner. Yuksek Performans yoksa
        (Modern Standby dizustu bilgisayarlarda gizlidir) plan degistirilmez; Dengeli'ye asla gecilmez.
        RAM adimi yonetici ister; yonetici degilse atlanir ve oyle bildirilir.
    .PARAMETER Undo
        Kaydedilen onceki guc planina doner ve kaydi siler.
    #>
    [CmdletBinding()]
    param([switch]$Undo)
    $highPerformance = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
    $stateDir = Join-Path $env:LOCALAPPDATA 'KaanUtil'
    $statePath = Join-Path $stateDir 'gameboost-guc-plani.txt'

    if ($Undo) {
        if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
            Write-Host "  [!] Kayitli onceki guc plani yok; gameboost bu bilgisayarda plan degistirmemis." -ForegroundColor Yellow
            return
        }
        $saved = ([string](Get-Content -LiteralPath $statePath -Raw -ErrorAction SilentlyContinue)).Trim()
        if ($saved -notmatch '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$') {
            Write-Host "  [HATA] Kayitli guc plani okunamadi: $statePath" -ForegroundColor Red
            return
        }
        $global:LASTEXITCODE = 0
        powercfg.exe /setactive $saved 2>$null
        if ($LASTEXITCODE -eq 0) {
            Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
            Write-Host "  [OK] Onceki guc planina donuldu ($saved)." -ForegroundColor Green
        } else {
            Write-Host ("  [!] Onceki plan etkinlestirilemedi (powercfg cikis kodu {0}); kayit korundu: {1}" -f $LASTEXITCODE, $statePath) -ForegroundColor Yellow
        }
        return
    }

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    Write-Host "   [GAMEBOOST] OYUN MODU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Magenta

    # Uretilmeyen bir etkiyi iddia etmek yok: her adimin sonucu olculup oyle bildirilir
    $current = Get-KaanProfileActivePowerScheme
    if ($current -eq $highPerformance) {
        Write-Host "  [OK] Guc plani zaten Yuksek Performans." -ForegroundColor Green
    } else {
        $savedNow = $false
        if ($current -and -not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
            try {
                $null = New-Item -ItemType Directory -Path $stateDir -Force -ErrorAction Stop
                Set-Content -LiteralPath $statePath -Value $current -Encoding ASCII -ErrorAction Stop
                $savedNow = $true
            } catch {
                Write-Host "  [!] Onceki guc plani kaydedilemedi; geri donus icin plan degistirilmedi: $($_.Exception.Message)" -ForegroundColor Yellow
                $current = $null
            }
        }
        if ($current) {
            $global:LASTEXITCODE = 0
            powercfg.exe /setactive $highPerformance 2>$null
            if ($LASTEXITCODE -eq 0) {
                Write-Host "  [OK] Guc plani: Yuksek Performans (geri almak icin: gameboost -Undo)." -ForegroundColor Green
            } else {
                $code = $LASTEXITCODE
                # Plan degismediyse bu calistirmada yazilan kayit da geri alinir: yoksa sonraki bir gameboost, sonradan
                # secilen plani degil bu eski plani "onceki plan" sayardi (Sonnet incelemesinde bulundu)
                if ($savedNow) { Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue }
                Write-Host ("  [!] Yuksek Performans plani bu sistemde yok ya da etkinlestirilemedi (powercfg {0}); mevcut plan korundu." -f $code) -ForegroundColor Yellow
            }
        } elseif (-not (Get-KaanProfileActivePowerScheme)) {
            Write-Host "  [!] Etkin guc plani okunamadi; plan degistirilmedi." -ForegroundColor Yellow
        }
    }

    $isAdmin = (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($isAdmin) {
        $null = ramtemizle -PassThru
    } else {
        Write-Host "  [-] Bekleme RAM temizligi atlandi: yonetici gerekir (yukselt gameboost)." -ForegroundColor DarkGray
    }

    try {
        Clear-DnsClientCache -ErrorAction Stop
        Write-Host "  [OK] DNS onbellegi temizlendi." -ForegroundColor Green
    } catch {
        Write-Host "  [-] DNS onbellegi temizlenemedi: $($_.Exception.Message)" -ForegroundColor DarkGray
    }
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    Write-Host ""
}

function global:oyun     { gameboost @args }

function global:oyunmodu { gameboost @args }

function global:oyunmodu-kapat { gameboost -Undo }

# TEMIZLE: Temp, CrashDump, DNS ve Geri Donusum Kutusu Hizli Temizligi
function global:temizle {
    <#
    .SYNOPSIS
        Temp, CrashDump ve DNS onbellegini GUVENLI sekilde temizler.
    .DESCRIPTION
        Eski surum %TEMP% agacini yas filtresi ve izin listesi OLMADAN siliyordu.
        Bu, calisan gelistirme araclarini (MCP sunuculari,
        IDE'ler, node) bozar: bu araclar acik dosyalarini ve soket/oturum
        durumlarini %TEMP% altinda tutar. Ayni kusur depo tarafinda
        Invoke-KaanTweak/CleanTempFiles icin daha once tespit edilip duzeltilmisti;
        profil surumu geride kalmisti.

        Kurallar:
          - 24 saatten YENI hicbir sey silinmez (varsayilan, -MinAgeHours ile ayarlanir).
          - Guvenilir arac kok dizinlerine hic dokunulmaz. Guven %TEMP%'in KENDISINE
            degil, ARAC DIZINLERINE verilir; yoksa izin listesi gercek dropper'lari
            da korurdu.
          - Dizinin LastWriteTime'i icindeki dosyalar degisince guncellenmez;
            bu yuzden CreationTime ile birlikte EN YENI damga esas alinir.
          - Prefetch ARTIK VARSAYILAN OLARAK SILINMEZ: silmek uygulama acilis
            surelerini OLCULEBILIR SEKILDE KOTULESTIRIR (dusuk gecikme hedefiyle
            celisir). Gercekten isteniyorsa -IncludePrefetch ile.
          - Geri Donusum Kutusu yalniz -GeriDonusum ile bosaltilir. Eskiden her
            calistirmada sorusuz ve kalici olarak bosaltiliyordu; "temp temizligi"
            isteyen birinin sildigi dosyalari geri alma sansi da gidiyordu.
    #>
    [CmdletBinding()]
    param(
        [int]$MinAgeHours = 24,
        [switch]$IncludePrefetch,
        [Alias('IncludeRecycleBin')]
        [switch]$GeriDonusum
    )

    Write-Host ""
    Write-Host "  * Sistem gecici dosyalari ve onbellekler temizleniyor..." -ForegroundColor Cyan

    # Guvenilir arac kok dizinleri - SABIT KULLANICI ADI YOK, hepsi ortam
    # degiskenlerinden turetilir.
    $trustedRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Programs'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:APPDATA    'Code'),
        (Join-Path $env:APPDATA    'npm'),
        (Join-Path $env:USERPROFILE '.cache'),
        (Join-Path $env:USERPROFILE 'scoop')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

    function Test-KaanTrustedPath {
        param([string]$Path, [string[]]$Roots)
        # Duz StartsWith YANLIS olur: "C:\X\Ollama2" yolunu "C:\X\Ollama" altinda
        # sanar. DIZIN SINIRINA saygi gostermek icin sona ayirici eklenir.
        foreach ($r in $Roots) {
            $rNorm = $r.TrimEnd('\') + '\'
            if (($Path.TrimEnd('\') + '\').StartsWith($rNorm, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }

    $esik = (Get-Date).AddHours(-[Math]::Abs($MinAgeHours))
    $silinen = 0; $korunan = 0

    foreach ($kok in @($env:TEMP, "$env:SystemRoot\Temp", (Join-Path $env:LOCALAPPDATA 'CrashDumps'))) {
        if (-not $kok -or -not (Test-Path -LiteralPath $kok)) { continue }
        foreach ($item in @(Get-ChildItem -LiteralPath $kok -Force -ErrorAction SilentlyContinue)) {
            # En YENI damga: dizinlerde LastWriteTime yanilticidir.
            $damga = if ($item.CreationTime -gt $item.LastWriteTime) { $item.CreationTime } else { $item.LastWriteTime }
            if ($damga -gt $esik) { $korunan++; continue }
            if (Test-KaanTrustedPath -Path $item.FullName -Roots $trustedRoots) { $korunan++; continue }
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath $item.FullName)) { $silinen++ } else { $korunan++ }
        }
    }

    if ($IncludePrefetch -and (Test-Path -LiteralPath "$env:SystemRoot\Prefetch")) {
        Get-ChildItem -LiteralPath "$env:SystemRoot\Prefetch" -Force -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
        Write-Host "  [!] Prefetch temizlendi - ilk acilislar bir sureligine YAVASLAYACAK." -ForegroundColor DarkYellow
    }

    Write-Host ("  [OK] {0} oge silindi, {1} oge korundu ({2} saatten yeni, kullanimda veya guvenilir arac dizini)." -f $silinen, $korunan, [Math]::Abs($MinAgeHours)) -ForegroundColor Green
    try {
        Clear-DnsClientCache -ErrorAction Stop
        Write-Host "  [OK] DNS onbellegi temizlendi." -ForegroundColor Green
    } catch {
        Write-Host "  [-] DNS onbellegi temizlenemedi: $($_.Exception.Message)" -ForegroundColor DarkGray
    }
    if ($GeriDonusum) {
        try {
            Clear-RecycleBin -Force -ErrorAction Stop
            Write-Host "  [OK] Geri Donusum Kutusu bosaltildi." -ForegroundColor Green
        } catch {
            Write-Host "  [-] Geri Donusum Kutusu bosaltilamadi: $($_.Exception.Message)" -ForegroundColor DarkGray
        }
    } else {
        Write-Host "  [-] Geri Donusum Kutusu'na dokunulmadi (bosaltmak icin: temizle -GeriDonusum)." -ForegroundColor DarkGray
    }
    Write-Host ""
}

# DURUM: Canli Donanim, RAM %, Disk ve Uptime HUD Tablosu
function global:durum {
    <#
    .SYNOPSIS
        Canli donanim, RAM %, disk ve uptime HUD tablosu.
    #>
    [CmdletBinding()]
    param()
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $totRam = if ($os) { [math]::Round($os.TotalVisibleMemorySize / 1MB, 1) } else { 0 }
    $freeRam = if ($os) { [math]::Round($os.FreePhysicalMemory / 1MB, 1) } else { 0 }
    $usedRam = [math]::Round($totRam - $freeRam, 1)
    $ramPct = if ($totRam -gt 0) { [math]::Round(($usedRam / $totRam) * 100) } else { 0 }
    $up = if ($os -and $os.LastBootUpTime) { (Get-Date) - $os.LastBootUpTime } else { [timespan]::Zero }

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [SISTEM DURUMU] DONANIM VE KAYNAK OZETI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("  | Isletim Sistemi : {0} (Build {1})" -f $os.Caption, $os.BuildNumber) -ForegroundColor White
    Write-Host ("  | Calisma Suresi  : {0} gun, {1} saat, {2} dk" -f $up.Days, $up.Hours, $up.Minutes) -ForegroundColor White
    Write-Host ("  | Bellek (RAM)    : {0} GB / {1} GB (%{2} Dolu, {3} GB Bos)" -f $usedRam, $totRam, $ramPct, $freeRam) -ForegroundColor Cyan
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.Size -and $_.Size -gt 0) {
            $t = [math]::Round($_.Size / 1GB, 1); $f = [math]::Round($_.FreeSpace / 1GB, 1); $u = [math]::Round($t - $f, 1)
            $pct = if ($t -gt 0) { [math]::Round(($u/$t)*100) } else { 0 }
            Write-Host ("  | Surucu [{0}]     : {1} GB / {2} GB (%{3} Dolu, {4} GB Bos)" -f $_.DeviceID, $u, $t, $pct, $f) -ForegroundColor Gray
        }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:uptime {
    <#
    .SYNOPSIS
        Sistemin, Windows oturumunun ve bu terminalin ne zamandir acik oldugunu gosterir.
    .DESCRIPTION
        Sistem suresi son tam acilistan (LastBootUpTime) sayilir. Hizli Baslangic aciksa
        "Kapat" cekirdegi hazirda beklettigi icin sureyi sifirlamaz; "Yeniden baslat" sifirlar.
        Oturum suresi bu oturumdaki ilk explorer.exe'nin baslangicindan okunur.
    .PARAMETER Pretty
        Linux 'uptime -p' aliskanligi icin kabul edilir; cikti zaten okunur bicimdedir. Kabul
        edilmeseydi -p ortak parametrelerle (PipelineVariable / ProgressAction) karisip anlasilmaz
        bir hata verirdi.
    #>
    [CmdletBinding()]
    param([Alias('p')][switch]$Pretty)
    $now = Get-Date
    $formatSpan = {
        param([TimeSpan]$Span)
        if ($Span.Days -gt 0) { '{0} gun {1:D2} sa {2:D2} dk' -f $Span.Days, $Span.Hours, $Span.Minutes }
        else { '{0:D2} sa {1:D2} dk' -f $Span.Hours, $Span.Minutes }
    }

    $boot = $null
    try {
        $boot = (Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
    } catch { Write-KaanProfileTrace -Scope "uptime" -Message "Acilis zamani okunamadi: $($_.Exception.Message)" }

    $shellProcess = Get-Process -Id $PID
    $logon = $null
    try {
        $logon = Get-Process -Name explorer -ErrorAction SilentlyContinue |
            Where-Object { $_.SessionId -eq $shellProcess.SessionId -and $_.StartTime } |
            Sort-Object StartTime | Select-Object -First 1 -ExpandProperty StartTime
    } catch { Write-KaanProfileTrace -Scope "uptime" -Message "Oturum baslangici okunamadi: $($_.Exception.Message)" }

    Write-Host ""
    if ($boot) {
        Write-Host ("  Sistem acik      : {0}   (acilis {1:yyyy-MM-dd HH:mm})" -f (& $formatSpan ($now - $boot)), $boot) -ForegroundColor Cyan
    } else {
        Write-Host "  Sistem acik      : okunamadi (ayrinti: kaantrace)" -ForegroundColor Yellow
    }
    if ($logon) {
        Write-Host ("  Windows oturumu  : {0}   (giris {1:yyyy-MM-dd HH:mm})" -f (& $formatSpan ($now - $logon)), $logon) -ForegroundColor Cyan
    }
    Write-Host ("  Bu terminal      : {0}   (baslangic {1:HH:mm})" -f (& $formatSpan ($now - $shellProcess.StartTime)), $shellProcess.StartTime) -ForegroundColor Cyan
    Write-Host ""
}

# ==============================================================================
#  STEALER & ZARARLI YAZILIM AVCISI (INFOSTEALER SENTRY)
# ==============================================================================

function global:stealer-tara {
    <#
    .SYNOPSIS
        Discord token grabber, supheli autorun, startup droplari ve hosts zehirlenmelerini tarar.
    #>
    [CmdletBinding()]
    param()
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host "   [STEALER SENTRY] GUVENLIK, DISCORD/TOKEN & ZARARLI YAZILIM TARAMASI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Red

    $threatCount = 0

    # 1. Discord Desktop Core Webhook / Grabber Enjeksiyonu
    $discordCore = @(
        "$env:APPDATA\discord\*\modules\discord_desktop_core\index.js",
        "$env:APPDATA\discordcanary\*\modules\discord_desktop_core\index.js",
        "$env:APPDATA\discordptb\*\modules\discord_desktop_core\index.js",
        "$env:LOCALAPPDATA\Discord\app-*\modules\discord_desktop_core*\index.js"
    )
    foreach ($pat in $discordCore) {
        $files = Get-ChildItem -Path $pat -File -ErrorAction SilentlyContinue
        foreach ($f in @($files)) {
            $code = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction SilentlyContinue
            # CultureInvariant: tr-TR kabugunda -match 'PASTEBIN.COM' yazimini kaciriyordu
            if ([regex]::IsMatch([string]$code, "webhook|api/webhooks|grabber|pastebin\.com|ngrok", 'IgnoreCase, CultureInvariant')) {
                Write-Host ("  [!] KRITIK: Discord modulunde token grabber izi bulundu: {0}" -f $f.FullName) -ForegroundColor Red
                $threatCount++
            }
        }
    }

    # 2. Supheli Baslangic Kayitlari (Run / RunOnce)
    foreach ($hive in @("HKCU:\Software\Microsoft\Windows\CurrentVersion\Run", "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run")) {
        if (Test-Path $hive) {
            $props = (Get-ItemProperty -LiteralPath $hive -ErrorAction SilentlyContinue).PSObject.Properties
            foreach ($p in $props) {
                if ($p.Name -notmatch "^PS" -and [string]$p.Value) {
                    $val = [string]$p.Value
                    # CultureInvariant: tr-TR'de 'WSCRIPT.EXE' -match 'wscript' False doner (I/ı).
                    if ([regex]::IsMatch($val, "temp\\|AppData\\Local\\Temp|powershell.*-enc|wscript|cscript|mshta", 'IgnoreCase, CultureInvariant')) {
                        Write-Host ("  [!] SUPHELI AUTORUN: {0} -> {1}" -f $p.Name, $val) -ForegroundColor Yellow
                        $threatCount++
                    }
                }
            }
        }
    }

    # 3. Startup Klasoru Betik ve Gizli Droplari
    $startupDirs = @(
        "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup",
        "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup"
    )
    foreach ($sDir in $startupDirs) {
        if (Test-Path $sDir) {
            $drops = Get-ChildItem -LiteralPath $sDir -Filter "*.*" -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @(".vbs", ".bat", ".ps1", ".cmd", ".scr", ".hta") }
            foreach ($d in $drops) {
                Write-Host ("  [!] SUPHELI BASLANGIC BETIGI: {0}" -f $d.FullName) -ForegroundColor Yellow
                $threatCount++
            }
        }
    }

    # 4. Hosts Dosyasi Oyun / Guvenlik / Kripto Yonlendirmeleri
    $hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
    if (Test-Path $hosts) {
        $targets = @("discord\.com", "steampowered\.com", "steamcommunity\.com", "roblox\.com", "riotgames\.com", "epicgames\.com", "github\.com", "binance", "coinbase")
        foreach ($l in @(Get-Content -Path $hosts -ErrorAction SilentlyContinue)) {
            foreach ($t in $targets) {
                # CultureInvariant: tr-TR kabukta '0.0.0.0 DISCORD.COM' -match 'discord\.com' False doner
                # ve buyuk harfle yazilmis sahte yonlendirme gozden kacardi.
                if ($l -match "^\s*[0-9]" -and [regex]::IsMatch($l, $t, 'IgnoreCase, CultureInvariant')) {
                    Write-Host ("  [!] KRITIK: Hosts dosyasinda sahte yonlendirme: {0}" -f $l.Trim()) -ForegroundColor Red
                    $threatCount++
                }
            }
        }
    }

    if ($threatCount -eq 0) {
        Write-Host "  [OK] Sistem temiz! Bilinen Discord grabber, supheli autorun ve hosts saptirmasi bulunamadi." -ForegroundColor Green
    } else {
        Write-Host ("  [UYARI] Toplam {0} supheli veya zararli girdi tespit edildi!" -f $threatCount) -ForegroundColor Red
    }
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host ""
}

function global:stealercheck { stealer-tara }

function global:antistealer  { stealer-tara }

function global:betik-incele {
    <#
    .SYNOPSIS
        Calistirmadan once betik (.ps1, .bat, .cmd) icerigini stealer ve zararli kalip analizinden gecirir.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-Host "  [!] Dosya bulunamadi: $Path" -ForegroundColor Red
        return
    }

    $content = Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue
    $threats = [System.Collections.Generic.List[string]]::new()
    # CultureInvariant: bu profil kullanicinin tr-TR kabugunda calisir; -match orada 'DISCORD.COM',
    # 'API.TELEGRAM.ORG', '[CONVERT]::FROMBASE64STRING' veya 'ATOMIC' yazimini kaciriyordu (I/ı).
    if ([regex]::IsMatch([string]$content, "discord\.com/api/webhooks/[0-9]+/", 'IgnoreCase, CultureInvariant')) { $threats.Add("KRITIK: Discord Webhook sizdirma kanali bulundu!") }
    if ([regex]::IsMatch([string]$content, "api\.telegram\.org/bot[0-9]+:", 'IgnoreCase, CultureInvariant')) { $threats.Add("KRITIK: Telegram Bot API sizdirma tokeni bulundu!") }
    if ([regex]::IsMatch([string]$content, "\[System\.Convert\]::FromBase64String|\[Convert\]::FromBase64String", 'IgnoreCase, CultureInvariant')) { $threats.Add("UYARI: Karartilmis (Base64) kod cozucu bulundu.") }
    if ([regex]::IsMatch([string]$content, "Invoke-Expression|\bIEX\b|iex\s*\(", 'IgnoreCase, CultureInvariant')) { $threats.Add("UYARI: Dinamik calistirici (IEX / Invoke-Expression) bulundu.") }
    if ([regex]::IsMatch([string]$content, "amsiInitFailed|AmsiScanBuffer", 'IgnoreCase, CultureInvariant')) { $threats.Add("KRITIK: AMSI guvenlik atlatma/baypas kodu bulundu!") }
    if ([regex]::IsMatch([string]$content, "Exodus|Atomic|Metamask|Electrum", 'IgnoreCase, CultureInvariant')) { $threats.Add("UYARI: Kripto cuzdan dizinlerine erisim deseni tespit edildi.") }

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   [BETIK ANALIZI] {0}" -f [IO.Path]::GetFileName($Path)) -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    if ($threats.Count -eq 0) {
        Write-Host "  [TEMIZ] Belirgin stealer veya zararli kod deseni bulunamadi." -ForegroundColor Green
    } else {
        foreach ($t in $threats) { Write-Host ("  [!] " + $t) -ForegroundColor Red }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:safe-run     { betik-incele @args }

function global:script-audit { betik-incele @args }

# ==============================================================================
#  GELISTIRICI, GUC & GUVENLIK KISAYOLLARI
# ==============================================================================

# Yonetici Terminali Ac (Mevcut dizini korur; PS7 veya PS5.1 tespit eder)
function global:admin {
    [CmdletBinding()]
    param()
    # Calisan kabugun kendi exe'si acilir. PATH'te aranan 'pwsh.exe', kullanicinin yazabildigi
    # bir PATH klasorune birakilmis sahte bir pwsh.exe'yi yonetici olarak calistirabilirdi. ISE gibi
    # -NoExit / -EncodedCommand almayan bir ana bilgisayarda bu surumun kendi kabugu kullanilir.
    $hostExe = (Get-Process -Id $PID).Path
    if (-not $hostExe -or [System.IO.Path]::GetFileName($hostExe) -notin @('pwsh.exe', 'powershell.exe')) {
        $hostExe = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
    }
    # Tek tirnak KACISLANIR ve komut Base64 gecer: icinde ' veya bosluk olan bir dizin
    # (orn. "D:\Kaan's Proje") komutu bozamaz ve kod calistirmaya donusturemez.
    $command = "Set-Location -LiteralPath '{0}'" -f $PWD.Path.Replace("'", "''")
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($command))
    try {
        Start-Process -FilePath $hostExe -Verb RunAs -ArgumentList @('-NoExit', '-EncodedCommand', $encoded) -ErrorAction Stop
    } catch {
        Write-Warning "Yonetici terminali acilamadi (UAC onayi verilmemis olabilir): $($_.Exception.Message)"
    }
}

function global:sudo {
    # Windows 11 24H2'nin kendi sudo'su bir komutu yonetici olarak calistirir; bu tanim onu eziyor ve
    # argumanlari yutuyordu. Komut verilmisse yerel sudo.exe (yalniz System32'deki; PATH'te aranan bir
    # sudo.exe kullanicinin yazabildigi bir klasorden gelebilirdi) aynen calistirilir. Komutsuz ya da
    # sudo.exe yoksa eskisi gibi yonetici penceresi acilir.
    $nativeSudo = Get-KaanProfileNativeSudo
    if ($args.Count -gt 0 -and $nativeSudo) {
        & $nativeSudo @args
        return
    }
    if ($args.Count -gt 0) {
        Write-Host "  [!] Windows sudo bu sistemde yok; komut calistirilmadi. Yonetici penceresi aciliyor (komut icin: yukselt <komut>)." -ForegroundColor Yellow
    }
    admin
}

function global:Get-KaanProfileNativeSudo {
    <#
    .SYNOPSIS
        Windows 11'in yerel sudo.exe yolu (System32), yoksa $null.
    #>
    [CmdletBinding()]
    param()
    $path = Join-Path $env:SystemRoot 'System32\sudo.exe'
    if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    return $null
}

function global:su   { admin }

function global:yukselt {
    <#
    .SYNOPSIS
        Bir profil komutunu yeni bir YONETICI penceresinde calistirir (UAC onayi ister).
    .DESCRIPTION
        Komut adi yalniz bu profilde tanimli bir fonksiyon olabilir. Arguman metni birlestirilip
        calistirilmaz: her arguman tek tirnakli sabit olarak gecirilir (icindeki ' ikilenir);
        yalniz -Ad bicimindeki parametre adlari oldugu gibi kalir. Komut satiri -EncodedCommand
        ile tasinir, boylece kabuk ayristirmasi araya giremez.
    .EXAMPLE
        yukselt mmcss-ayar
    .EXAMPLE
        yukselt token-koru -DryRun
    #>
    # [Parameter] ozniteligi fonksiyonu zaten gelismis yapar; [CmdletBinding()] bunu yalniz acikca yazar
    [CmdletBinding()]
    param(
        # Tab: bu profilin tanimladigi komutlar (yukselt yalniz bunlari calistirir)
        [Parameter(Mandatory = $true, Position = 0)]
        [ArgumentCompleter({
            param($commandName, $parameterName, $wordToComplete)
            $profileFile = (Get-Command -Name yukselt -CommandType Function -ErrorAction SilentlyContinue).ScriptBlock.File
            Get-Command -Name "$wordToComplete*" -CommandType Function -ErrorAction Ignore |
                Where-Object { $_.ScriptBlock.File -eq $profileFile -and $_.Name -cmatch '^[A-Za-z][A-Za-z0-9_-]*$' } |
                ForEach-Object { $_.Name } | Sort-Object -Unique
        })]
        [string]$Komut,

        [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
        [string[]]$Argumanlar
    )

    if ($Komut -cnotmatch '^[A-Za-z][A-Za-z0-9_-]*$' -or -not (Get-Command -Name $Komut -CommandType Function -ErrorAction SilentlyContinue)) {
        Write-Host "  [!] '$Komut' bu profilde tanimli bir komut degil." -ForegroundColor Yellow
        return
    }

    $literal = { param([string]$Value) "'" + $Value.Replace("'", "''") + "'" }
    $parts = New-Object 'System.Collections.Generic.List[string]'
    $root = Get-KaanProfileRoot
    if ($root) { $parts.Add('$env:KAANUTIL_HOME = ' + (& $literal $root) + ';') }
    $parts.Add('& ' + (& $literal $Komut))
    foreach ($argument in @($Argumanlar)) {
        if ([string]::IsNullOrEmpty($argument)) { continue }
        if ($argument -cmatch '^-[A-Za-z][A-Za-z0-9]*:?$') { $parts.Add($argument) } else { $parts.Add((& $literal $argument)) }
    }
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes(($parts -join ' ')))
    $shell = (Get-Process -Id $PID).Path

    try {
        Start-Process -FilePath $shell -Verb RunAs -ArgumentList @('-NoExit', '-EncodedCommand', $encoded) -ErrorAction Stop | Out-Null
        Write-Host "  [OK] '$Komut' yonetici penceresinde baslatildi." -ForegroundColor Green
    } catch {
        Write-KaanProfileTrace -Scope "Elevation" -Message "yukselt ${Komut}: $($_.Exception.Message)"
        Write-Host "  [!] Yonetici penceresi acilamadi (UAC reddedildi veya engellendi)." -ForegroundColor Yellow
    }
}

# [WAU] Winget Otomatik Arka Plan Guncelleme Yoneticisi
function global:wau {
    <#
    .SYNOPSIS
        Winget Otomatik Arka Plan Guncelleme Yoneticisi.
    #>
    [CmdletBinding()]
    param([ValidateSet('status', 'enable', 'disable', 'run', 'log')][string]$Action = 'status')
    $taskName = "KaanUtil-Winget-AutoUpdate"
    switch ($Action) {
        'enable' {
            $logDir = "$env:ProgramData\KaanToolbox\Logs"
            if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
            $logFile = Join-Path $logDir "WingetAutoUpdate.log"
            $logFileEscaped = $logFile.Replace("'", "''")
            $cmdArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command `"Start-Transcript -Path '$logFileEscaped' -Append; winget upgrade --all --include-unknown --accept-package-agreements --accept-source-agreements --silent --disable-interactivity; Stop-Transcript`""
            $taskAction = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $cmdArgs
            $trigger = New-ScheduledTaskTrigger -Daily -At 12:00
            $principal = New-ScheduledTaskPrincipal -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
            Register-ScheduledTask -TaskName $taskName -Action $taskAction -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
            Write-Host "  [OK] Gunluk Winget otomatik guncelleme aktif edildi (Her gun 12:00)." -ForegroundColor Green
        }
        'disable' {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            Write-Host "  [OK] Otomatik guncelleme gorevi kaldirildi." -ForegroundColor Green
        }
        'run' {
            Start-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            Write-Host "  [OK] Arka plan guncellemesi baslatildi." -ForegroundColor Green
        }
        'log' {
            $logFile = "$env:ProgramData\KaanToolbox\Logs\WingetAutoUpdate.log"
            if (Test-Path $logFile) { Get-Content $logFile -Tail 30 } else { Write-Host "Henuz log kaydi yok." -ForegroundColor Yellow }
        }
        default {
            $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            Write-Host ("  | WAU Gorev Durumu: {0} (Yonetim: wau enable | wau disable | wau run | wau log)" -f $(if ($task) { 'AKTIF' } else { 'DEVRE DISI' })) -ForegroundColor Cyan
        }
    }
}


# --- BEGIN ARSENIK-CLI SYNC: SYSTEM ---
# Source: arsenik-cli (local:2fe8b73) via tools/Sync-KaanProfile.ps1
function global:Initialize-ArsenikTheme {
    [CmdletBinding()]
    param()
    if ($global:ArsenikTheme) { return }
    $esc = [char]0x1b
    $global:ArsenikTheme = @{
        Reset   = "$esc[0m"
        Bold    = "$esc[1m"
        Dim     = "$esc[2m"
        Cyan    = "$esc[38;2;125;207;255m"
        Blue    = "$esc[38;2;122;162;247m"
        Purple  = "$esc[38;2;187;154;247m"
        Green   = "$esc[38;2;158;206;106m"
        Amber   = "$esc[38;2;224;175;104m"
        Yellow  = "$esc[38;2;224;175;104m"
        Red     = "$esc[38;2;247;118;142m"
        Text    = "$esc[38;2;192;202;245m"
        Muted   = "$esc[38;2;108;118;153m"
        Border  = "$esc[38;2;65;72;104m"
        Surface = "$esc[48;2;26;27;38m"
        Ok      = "$esc[38;2;158;206;106m"
        Warn    = "$esc[38;2;224;175;104m"
        Err     = "$esc[38;2;247;118;142m"
        Bad     = "$esc[38;2;247;118;142m"
        Accent  = "$esc[38;2;125;207;255m"
        Track   = "$esc[38;2;65;72;104m"
    }
}
function global:Write-ArsenikTrace {
    [CmdletBinding()]
    param([string]$Scope, [string]$Message)
    Write-KaanProfileTrace -Scope $Scope -Message $Message
}
function global:Get-ArsenikColor {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Name = 'Text'
    )
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }
    if ([string]::IsNullOrWhiteSpace($Name)) { return $global:ArsenikTheme['Text'] }
    if ($global:ArsenikTheme.ContainsKey($Name)) { return $global:ArsenikTheme[$Name] }
    return $global:ArsenikTheme['Text']
}

function global:Format-ArsenikTruncate {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Text,
        [ValidateRange(4, 512)]
        [int]$MaxLength = 30
    )
    if ($null -eq $Text) { return '' }
    if ($Text.Length -le $MaxLength) { return $Text }
    return ($Text.Substring(0, $MaxLength - 3) + '...')
}

function global:Write-ArsenikBanner {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        [string]$Subtitle = '',
        [string]$Accent = 'Blue',
        [ValidateRange(40, 140)]
        [int]$Width = 64
    )
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }
    $t = $global:ArsenikTheme
    $g = $global:ArsenikGlyphs
    $cAcc = Get-ArsenikColor -Name $Accent
    $maxConsoleWidth = 120
    try {
        if ($Host.UI -and $Host.UI.RawUI -and $Host.UI.RawUI.BufferSize.Width -gt 44) {
            $maxConsoleWidth = $Host.UI.RawUI.BufferSize.Width - 4
        }
    } catch { $null = $_ }
    $effectiveWidth = if ($PSBoundParameters.ContainsKey('Width')) { [math]::Min($Width, $maxConsoleWidth) } else { [math]::Min(64, $maxConsoleWidth) }
    $rule = ([string]$g.H) * [math]::Max(40, $effectiveWidth)

    Write-Host ''
    Write-Host ("  {0}{1}{2}{3}" -f $cAcc, $t.Bold, $Title, $t.Reset)
    if (-not [string]::IsNullOrWhiteSpace($Subtitle)) {
        Write-Host ("  {0}{1}{2}" -f $t.Muted, $Subtitle, $t.Reset)
    }
    Write-Host ("  {0}{1}{2}" -f $t.Muted, $rule, $t.Reset)
}

function global:Write-ArsenikSection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        [string]$Accent = 'Blue'
    )
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }
    $t = $global:ArsenikTheme
    $cAcc = Get-ArsenikColor -Name $Accent
    Write-Host ("`n  {0}{1}{2}{3}" -f $cAcc, $t.Bold, $Title, $t.Reset)
}

function global:Write-ArsenikSectionEnd {
    [CmdletBinding()]
    param()
}

function global:Write-ArsenikKV {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Key,
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Value = '',
        [ValidateRange(6, 40)]
        [int]$KeyWidth = 18,
        [string]$ValueColor = 'Text',
        [string]$Accent = 'Cyan'
    )
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }
    $t = $global:ArsenikTheme
    $cVal = Get-ArsenikColor -Name $ValueColor
    $cKey = if ($PSBoundParameters.ContainsKey('Accent')) { Get-ArsenikColor -Name $Accent } else { $t.Muted }
    $fmt = "  {0}{1,-$KeyWidth}{2}  {3}{4}{2}"
    Write-Host ($fmt -f $cKey, $Key, $t.Reset, $cVal, $Value)
}

function global:Format-ArsenikBar {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [double]$Percent = 0,
        [ValidateRange(4, 60)]
        [int]$Width = 18,
        [switch]$ShowPercent
    )
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }
    $t = $global:ArsenikTheme
    $g = $global:ArsenikGlyphs
    $clamped = [math]::Max(0.0, [math]::Min(100.0, $Percent))
    $filled = [int][math]::Round(($clamped / 100.0) * $Width)
    if ($filled -gt $Width) { $filled = $Width }
    $empty = $Width - $filled

    $barColor = if ($clamped -lt 65.0) {
        $t.Green
    } elseif ($clamped -le 85.0) {
        $t.Amber
    } else {
        $t.Red
    }

    $fillStr = if ($filled -gt 0) { ([string]$g.Fill) * $filled } else { '' }
    $emptyStr = if ($empty -gt 0) { ([string]$g.Empty) * $empty } else { '' }
    $bar = "{0}{1}{2}{3}{4}" -f $barColor, $fillStr, $t.Muted, $emptyStr, $t.Reset

    if ($ShowPercent) {
        return ("{0} {1}{2,3:N0}%{3}" -f $bar, $t.Text, $clamped, $t.Reset)
    }
    return $bar
}

function global:Format-ArsenikBadge {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text,
        [ValidateSet('OK', 'Warn', 'Err', 'Info', 'Skip', 'Sim')]
        [string]$Level = 'Info'
    )
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }
    $t = $global:ArsenikTheme
    $color = switch ($Level) {
        'OK'   { $t.Green }
        'Warn' { $t.Amber }
        'Err'  { $t.Red }
        'Info' { $t.Cyan }
        'Skip' { $t.Muted }
        'Sim'  { $t.Purple }
        default { $t.Text }
    }
    return ("{0}{1}[{2}]{3}" -f $color, $t.Bold, $Text, $t.Reset)
}

function global:Format-ArsenikSparkline {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [double[]]$Values
    )
    if ($null -eq $Values -or @($Values).Count -eq 0) { return '' }
    $blocks = @(
        [char]0x2581, [char]0x2582, [char]0x2583, [char]0x2584,
        [char]0x2585, [char]0x2586, [char]0x2587, [char]0x2588
    )
    $min = ($Values | Measure-Object -Minimum).Minimum
    $max = ($Values | Measure-Object -Maximum).Maximum
    $span = $max - $min
    $sb = [System.Text.StringBuilder]::new($Values.Count)
    foreach ($v in $Values) {
        if ($span -le 0.0001) {
            [void]$sb.Append($blocks[3])
        } else {
            $idx = [int][math]::Floor((($v - $min) / $span) * 7.0)
            if ($idx -lt 0) { $idx = 0 }
            if ($idx -gt 7) { $idx = 7 }
            [void]$sb.Append($blocks[$idx])
        }
    }
    return $sb.ToString()
}

function global:arsenik-doktor {
    <#
    .SYNOPSIS
        Arsenik CLI profil saglik, yuklu alt sistem ve arac envanteri panosu.
    #>
    [CmdletBinding()]
    param()

    $uiPath = Join-Path $PSScriptRoot 'ui.ps1'
    if ((-not $global:ArsenikUiLoaded) -and (Test-Path -LiteralPath $uiPath)) { . $uiPath }
    if (-not $global:ArsenikTheme) { Initialize-ArsenikTheme }

    $t = $global:ArsenikTheme
    $isAdmin = Test-KaanProfileElevated -Quiet
    $loadedMods = if ($global:ArsenikLoadedSubsystems -and $global:ArsenikLoadedSubsystems.Count -gt 0) {
        ($global:ArsenikLoadedSubsystems.Keys | Sort-Object) -join ', '
    } else {
        '(henuz yok)'
    }
    $traceCount = if ($global:KaanProfileTrace) { $global:KaanProfileTrace.Count } else { 0 }
    $traceErrCount = if ($global:KaanProfileTrace) {
        @($global:KaanProfileTrace | Where-Object { $_ -match '(?i)\b(fail|failed|error|hata|not found|recursion|exception|hatasi)\b' }).Count
    } else { 0 }
    $cp = [Console]::OutputEncoding.CodePage

    Write-ArsenikBanner -Title 'ARSENIK DOKTOR | Profil Saglik & Arac Envanteri' -Subtitle ("PowerShell {0} ({1}) | PID: {2}" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition, $PID) -Accent 'Cyan'

    Write-ArsenikSection -Title 'OTURUM & PROFIL' -Accent 'Blue'
    Write-ArsenikKV -Key 'Yetki'            -Value $(if ($isAdmin) { 'Yonetici [ADMIN]' } else { 'Standart Kullanici' }) -ValueColor $(if ($isAdmin) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Konsol Kodlama'   -Value ("CodePage {0} ({1})" -f $cp, [Console]::OutputEncoding.EncodingName) -ValueColor $(if ($cp -eq 65001) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Yuklu AltSistem'  -Value $loadedMods -ValueColor 'Cyan'
    $traceSummary = if ($traceErrCount -eq 0) { "0 hata ({0} bilgi)" -f $traceCount } else { "{0} hata / {1} kayit (incele: kaantrace)" -f $traceErrCount, $traceCount }
    Write-ArsenikKV -Key 'Trace Gunlugu'    -Value $traceSummary -ValueColor $(if ($traceErrCount -eq 0) { 'Green' } else { 'Amber' })
    Write-ArsenikSectionEnd

    $tools = @(
        @{ Name = 'pwsh';       Cmd = 'pwsh.exe';           Args = @('--version') },
        @{ Name = 'winget';     Cmd = 'winget.exe';         Args = @('--version') },
        @{ Name = 'git';        Cmd = 'git.exe';            Args = @('--version') },
        @{ Name = 'eza';        Cmd = 'eza.exe';            Args = @('--version') },
        @{ Name = 'bat';        Cmd = 'bat.exe';            Args = @('--version') },
        @{ Name = 'fzf';        Cmd = 'fzf.exe';            Args = @('--version') },
        @{ Name = 'zoxide';     Cmd = 'zoxide.exe';         Args = @('--version') },
        @{ Name = 'rg';         Cmd = 'rg.exe';             Args = @('--version') },
        @{ Name = 'fd';         Cmd = 'fd.exe';             Args = @('--version') },
        @{ Name = 'gh';         Cmd = 'gh.exe';             Args = @('--version') },
        @{ Name = 'delta';      Cmd = 'delta.exe';          Args = @('--version') },
        @{ Name = 'starship';   Cmd = 'starship.exe';       Args = @('--version') },
        @{ Name = 'lazygit';    Cmd = 'lazygit.exe';        Args = @('--version') },
        @{ Name = 'nextdns';    Cmd = 'nextdns.exe';        Args = @('version') },
        @{ Name = 'bun';        Cmd = 'bun.exe';            Args = @('--version') },
        @{ Name = 'speedtest';  Cmd = 'speedtest.exe';      Args = @('--version') },
        @{ Name = 'librespeed'; Cmd = 'librespeed-cli.exe'; Args = @('--version') },
        @{ Name = 'iperf3';     Cmd = 'iperf3.exe';         Args = @('--version') },
        @{ Name = 'node';       Cmd = 'node.exe';           Args = @('--version') },
        @{ Name = 'python';     Cmd = 'python.exe';         Args = @('--version') },
        @{ Name = 'uv';         Cmd = 'uv.exe';             Args = @('--version') },
        @{ Name = 'cargo';      Cmd = 'cargo.exe';          Args = @('--version') },
        @{ Name = 'yt-dlp';     Cmd = 'yt-dlp.exe';         Args = @('--version') },
        @{ Name = 'ffmpeg';     Cmd = 'ffmpeg.exe';         Args = @('-version') }
    )

    Write-ArsenikSection -Title 'CLI ARAC ENVANTERI' -Accent 'Purple'
    foreach ($tool in $tools) {
        $found = Get-Command -Name $tool.Cmd -ErrorAction Ignore | Select-Object -First 1
        if ($found) {
            $ver = ''
            try {
                $raw = (& $found.Source @($tool.Args) 2>$null | Select-Object -First 1)
                if ($raw) { $ver = ([string]$raw).Trim() }
            } catch { $null = $_ }
            $badge = Format-ArsenikBadge -Text 'OK' -Level 'OK'
            $verShort = Format-ArsenikTruncate -Text $ver -MaxLength 44
            Write-Host ("  {0} {1,-12}{2} {3}{4}{2}" -f $badge, $tool.Name, $t.Reset, $t.Text, $verShort)
        } else {
            $badge = Format-ArsenikBadge -Text 'YOK' -Level 'Skip'
            Write-Host ("  {0} {1,-12}{2} {3}PATH icinde bulunamadi{2}" -f $badge, $tool.Name, $t.Reset, $t.Muted)
        }
    }
    Write-ArsenikSectionEnd
    Write-Host ''
}

function global:Remove-ArsenikAnsiAndSpinner {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyString()]
        [string]$Text,
        [switch]$KeepCarriageReturnLines
    )
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $clean = if ($Text.IndexOf([char]27) -ge 0) {
        [regex]::Replace($Text, '(?:\x1B\[[0-?]*[ -/]*[@-~]|\x1B\][^\x07]*(?:\x07|\x1B\\)|\x1B[@-_])', '')
    } else {
        $Text
    }
    if (-not $KeepCarriageReturnLines -and $clean.IndexOf([char]13) -ge 0) {
        $clean = [regex]::Replace($clean, '(?m)^[^\n]*\r(?!\n)', '')
    }
    return $clean
}

function global:Format-ArsenikCliArgument {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyString()]
        [string]$Value
    )
    if ([string]::IsNullOrEmpty($Value)) { return '""' }
    if ($Value -notmatch '[\s"]') { return $Value }
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return ('"' + $escaped + '"')
}

function global:Test-ArsenikUserPortablePackage {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [string]$PackageId
    )
    if ([string]::IsNullOrWhiteSpace($PackageId) -or [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        return $false
    }
    $userPkgRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (-not (Test-Path -LiteralPath $userPkgRoot -PathType Container)) {
        return $false
    }
    $filter = $PackageId + '_*'
    $userMatches = @(Get-ChildItem -LiteralPath $userPkgRoot -Filter $filter -Directory -ErrorAction SilentlyContinue)
    if ($userMatches.Count -eq 0) {
        return $false
    }
    if (-not [string]::IsNullOrWhiteSpace($env:ProgramFiles)) {
        $machinePkgRoot = Join-Path $env:ProgramFiles 'WinGet\Packages'
        if (Test-Path -LiteralPath $machinePkgRoot -PathType Container) {
            $machineMatches = @(Get-ChildItem -LiteralPath $machinePkgRoot -Filter $filter -Directory -ErrorAction SilentlyContinue)
            if ($machineMatches.Count -gt 0) {
                return $false
            }
        }
    }
    return $true
}

function global:Get-ArsenikWingetUpgradeList {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$WingetExe,
        [switch]$IncludeUnknown,
        [string]$Source,
        [int]$TimeoutSeconds = 120
    )

    $scanArgs = @('upgrade', '--locale', 'en-US', '--accept-source-agreements')
    if (-not [string]::IsNullOrWhiteSpace($Source)) { $scanArgs += @('--source', $Source) }
    if ($IncludeUnknown) { $scanArgs += '--include-unknown' }

    $scanProc = Invoke-ArsenikCliProcess -FilePath $WingetExe -ArgumentList $scanArgs -TimeoutSeconds $TimeoutSeconds
    $cleanOutput = Remove-ArsenikAnsiAndSpinner -Text $scanProc.Output
    $lines = $cleanOutput -split "`r?`n"
    $sepIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^-{20,}') { $sepIdx = $i; break }
    }

    $adminPackages = @(
        'Docker.DockerDesktop', 'Oracle.JavaRuntimeEnvironment', 'Proton.ProtonVPN',
        'Microsoft.PowerToys', 'Git.Git', 'Postman.Postman', 'Node.js', 'OpenJS.NodeJS',
        'Python.Launcher', 'Google.Chrome'
    )

    # Detect running processes that commonly lock upgrades
    $runningNames = @{}
    try {
        foreach ($p in (Get-Process -ErrorAction SilentlyContinue)) {
            if ($p.ProcessName) { $runningNames[$p.ProcessName.ToLowerInvariant()] = $true }
        }
    } catch { $null = $_ }

    $processHints = @{
        'Google.Chrome'            = @('chrome')
        'Microsoft.VisualStudioCode' = @('code')
        'Discord.Discord'          = @('discord')
        'Docker.DockerDesktop'     = @('docker desktop', 'com.docker.backend')
        'Microsoft.PowerToys'      = @('powertoys')
        'Microsoft.Edge'           = @('msedge')
        'Mozilla.Firefox'          = @('firefox')
        'Postman.Postman'          = @('postman')
        'Telegram.TelegramDesktop' = @('telegram')
        'WhatsApp.WhatsApp'        = @('whatsapp')
    }

    $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
    $rawItems = [System.Collections.Generic.List[PSCustomObject]]::new()

    if ($sepIdx -gt 0) {
        $header = $lines[$sepIdx - 1]
        if ($header -match '(?i)^(?<NameCol>(?:Name|Ad|Isim)\s+)(?<IdCol>(?:Id|Kimlik|Tanitici)\s+)(?<VerCol>(?:Version|Surum)\s+)(?<AvailCol>(?:Available|Kullanilabilir)\s*)' -or
            $header -match '(?i)^(?<NameCol>\S+\s+)(?<IdCol>\S+\s+)(?<VerCol>\S+\s+)(?<AvailCol>\S+\s*)') {
            $nameWidth = $Matches['NameCol'].Length
            $idWidth   = $Matches['IdCol'].Length
            $verWidth  = $Matches['VerCol'].Length
            $rowPattern = "^(?<Name>.{0,$nameWidth})(?<Id>.{0,$idWidth})(?<Ver>.{0,$verWidth})(?<Avail>.*)$"
            for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '(?i)^\d+\s+(?:upgrades available|yukseltme var|guncellestirme kullanilabilir|paket)') { break }
                if ($line -match $rowPattern) {
                    $pName = $Matches['Name'].Trim()
                    $packageId = $Matches['Id'].Trim()
                    $pVer = $Matches['Ver'].Trim()
                    $pAvail = ($Matches['Avail'].Trim() -split '\s{2,}')[0].Trim()
                    if (-not [string]::IsNullOrWhiteSpace($packageId) -and $packageId -notin @('Id', 'Kimlik', 'Tanitici')) {
                        $rawItems.Add([PSCustomObject]@{ Name = $pName; Id = $packageId; Current = $pVer; Available = $pAvail })
                    }
                }
            }
        }
        if ($rawItems.Count -eq 0) {
            for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '(?i)^\d+\s+(?:upgrades available|yukseltme var|guncellestirme kullanilabilir|paket)') { break }
                if ($line -cmatch '^\s*(?<Name>.+?)\s{2,}(?<Id>[A-Za-z0-9_\-\.\\]+)\s{2,}(?<Ver>\S+)\s{2,}(?<Avail>\S+)') {
                    $pName = $Matches['Name'].Trim()
                    $packageId = $Matches['Id'].Trim()
                    $pVer = $Matches['Ver'].Trim()
                    $pAvail = $Matches['Avail'].Trim()
                    if (-not [string]::IsNullOrWhiteSpace($packageId) -and $packageId -notin @('Id', 'Kimlik', 'Tanitici')) {
                        $rawItems.Add([PSCustomObject]@{ Name = $pName; Id = $packageId; Current = $pVer; Available = $pAvail })
                    }
                }
            }
        }
    }

    $idx = 0
    foreach ($item in $rawItems) {
        $idx++
        $isUserPortable = Test-ArsenikUserPortablePackage -PackageId $item.Id
        $reqAdmin = (-not $isUserPortable) -and (($item.Id -in $adminPackages) -or ($item.Id -match 'Docker|VPN|Runtime|Oracle|Java|System|Driver|Postman|PowerToys'))
        $hasConflict = $false
        if ($processHints.ContainsKey($item.Id)) {
            foreach ($procName in $processHints[$item.Id]) {
                if ($runningNames.ContainsKey($procName)) { $hasConflict = $true; break }
            }
        }
        $packages.Add([PSCustomObject]@{
            Index           = $idx
            Name            = $item.Name
            Id              = $item.Id
            Current         = $item.Current
            Available       = $item.Available
            RequiresAdmin   = $reqAdmin
            IsUserPortable  = $isUserPortable
            RunningConflict = $hasConflict
        })
    }

    return ,$packages
}

function global:Invoke-ArsenikWingetUpgrade {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$WingetExe,
        [Parameter(Mandatory = $true)]
        [PSCustomObject]$Package,
        [switch]$Silent,
        [switch]$Force,
        [string]$Source,
        [switch]$IsAdmin,
        [int]$TimeoutSeconds = 180
    )

    $effectiveIsAdmin = if ($PSBoundParameters.ContainsKey('IsAdmin')) { [bool]$IsAdmin } else { [bool](Test-KaanProfileElevated -Quiet) }
    $isUserPortable = if ($null -ne $Package.PSObject.Properties['IsUserPortable']) {
        [bool]$Package.IsUserPortable
    } else {
        Test-ArsenikUserPortablePackage -PackageId ([string]$Package.Id)
    }

    # Note: Do NOT pass --scope user when de-elevated; non-elevated user context targets user-portable packages natively.
    $upArgs = @('upgrade', '--id', $Package.Id, '--exact', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
    if (-not [string]::IsNullOrWhiteSpace($Source)) { $upArgs += @('--source', $Source) }
    if ($Silent) { $upArgs += '--silent' }
    if ($Force)  { $upArgs += '--force' }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $attempt = 0
    $maxAttempts = 2
    $procRes = $null
    $isLock = $false
    $deElevateTried = $false
    $usedDeElevation = $false
    $code = -1
    $cleanLog = ''

    $invokeRunner = {
        param([bool]$UseDeElevated)
        if ($UseDeElevated) {
            return (Invoke-ArsenikDeElevatedCliProcess -FilePath $WingetExe -ArgumentList $upArgs -TimeoutSeconds $TimeoutSeconds)
        }
        return (Invoke-ArsenikCliProcess -FilePath $WingetExe -ArgumentList $upArgs -TimeoutSeconds $TimeoutSeconds)
    }

    do {
        $attempt++
        if ($attempt -gt 1) {
            Start-Sleep -Seconds 2
        }
        $runDeElevated = $deElevateTried -or ($effectiveIsAdmin -and $isUserPortable)
        if ($runDeElevated) { $deElevateTried = $true }
        $procRes = & $invokeRunner $runDeElevated
        $code = $procRes.ExitCode
        $cleanLog = Remove-ArsenikAnsiAndSpinner -Text $procRes.CombinedLog

        if ((-not $procRes.TimedOut) -and ($code -eq -1978335107 -or $cleanLog -match '(?i)0x8A15007D|ADMIN_CONTEXT_ACTION_PROHIBITED') -and $effectiveIsAdmin -and -not $deElevateTried) {
            $deElevateTried = $true
            $runDeElevated = $true
            $procRes = & $invokeRunner $true
            $code = $procRes.ExitCode
            $cleanLog = Remove-ArsenikAnsiAndSpinner -Text $procRes.CombinedLog
        }

        if ($runDeElevated -and ($code -in @(0, 3010, -1978335189))) {
            $usedDeElevation = $true
        }

        $isLock = (-not $procRes.TimedOut) -and ($code -eq -1978335164 -or $code -eq 1618 -or $cleanLog -match '(?i)0x8A150044|another installation|\b1618\b')
    } while ($isLock -and $attempt -lt $maxAttempts)

    $sw.Stop()
    $durationSec = [math]::Round($sw.Elapsed.TotalSeconds, 1)

    $downloadMB = [double]0.0
    $sizeText = Remove-ArsenikAnsiAndSpinner -Text $procRes.CombinedLog -KeepCarriageReturnLines
    foreach ($logLine in ($sizeText -split "`r`n|`r|`n")) {
        if ($logLine -match '(\d+(?:\.\d+)?)\s*(MB|KB|GB)') {
            $val = [double]$Matches[1]
            $unit = $Matches[2].ToUpperInvariant()
            $mb = switch ($unit) {
                'KB' { $val / 1024.0 }
                'GB' { $val * 1024.0 }
                default { $val }
            }
            if ($mb -gt $downloadMB) { $downloadMB = [Math]::Round($mb, 2) }
        }
    }

    $rebootRequired = ($code -eq 3010)

    if ($procRes.TimedOut) {
        $isSuccess = $false
        $statusName = 'Zaman Asimi'
        $reason = "Zaman asimi (${TimeoutSeconds}s sure doldu)"
    } elseif ($code -in @(0, 3010, -1978335189)) {
        $isSuccess = $true
        $statusName = 'Basarili'
        $reason = if ($rebootRequired) { 'Basarili (Yeniden baslatma gerekli)' } elseif ($code -eq -1978335189) { 'Zaten guncel' } else { 'Basarili' }
    } else {
        $isSuccess = $false
        $statusName = 'Basarisiz'
        if ($code -eq -1978335107 -or $cleanLog -match '(?i)0x8A15007D|ADMIN_CONTEXT_ACTION_PROHIBITED') {
            $reason = 'Yonetici oturumunda kullanici-kapsamli (portable) paket guncellenemiyor; standart (Admin olmayan) terminalde calistirin (0x8A15007D)'
        } elseif ($code -eq 1618 -or $cleanLog -match '\b1618\b') {
            $reason = 'MSI yukleyici mesgul / baska kurulum suruyor (1618)'
        } elseif ($isLock) {
            $reason = 'Kaynak kilitli / baska kurulum suruyor (0x8A150044)'
        } elseif ($code -eq -1978335231 -or $cleanLog -match '(?i)0x8A150001') {
            $reason = 'WinGet dahili hatasi (0x8A150001)'
        } elseif ($code -eq -1978335217 -or $cleanLog -match '(?i)0x8A15000F') {
            $reason = 'Kaynak verisi eksik veya bulunamadi (0x8A15000F)'
        } elseif ($code -eq -1978335138 -or $cleanLog -match '(?i)0x8A15005E') {
            $reason = 'Kaynak veya sertifika uyusmazligi (0x8A15005E)'
        } elseif ($code -eq -2147024891 -or $cleanLog -match '(?i)0x80070005|Access is denied|Erisim engellendi') {
            $reason = 'Yonetici yetkisi gerekiyor (0x80070005)'
        } elseif ($cleanLog -match '(?i)running|close|calisiyor') {
            $reason = 'Uygulama arka planda calisiyor'
        } elseif ($cleanLog -match '(?i)hash|checksum') {
            $reason = 'Indirme karmasi (Hash) uyusmazligi'
        } elseif ($cleanLog -match '(?i)pinned|sabitlenmis') {
            $reason = 'Paket sabitlenmis (Pinned)'
        } else {
            $reason = "Kurulum hatasi (Cikis kodu: $code)"
        }
    }

    return [PSCustomObject]@{
        Name           = $Package.Name
        Id             = $Package.Id
        Current        = $Package.Current
        Available      = $Package.Available
        Success        = $isSuccess
        RebootRequired = $rebootRequired
        DeElevated     = $usedDeElevation
        ExitCode       = $code
        Status         = $statusName
        SizeMB         = $downloadMB
        DurationSec    = $durationSec
        Note           = $reason
    }
}

function global:guncelle-full {
    <#
    .SYNOPSIS
        Onaysiz 4-katmanli tam ekosistem guncelleyici (Winget + CLI + Moduller + Suruculer + Defender/WAU + Git).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Position = 0)][string]$Id,
        [string[]]$Exclude = @(),
        [switch]$Silent,
        [switch]$IncludeUnknown,
        [switch]$DryRun,
        [switch]$Force,
        [switch]$ListOnly,
        [switch]$Kapat,
        [switch]$PassThru,
        [string]$Source,
        [switch]$RefreshSources,
        [switch]$SkipGitSync,
        [switch]$SkipModules,
        [ValidateRange(30, 900)]
        [int]$TimeoutSeconds = 180
    )
    $params = @{}
    foreach ($k in $PSBoundParameters.Keys) { $params[$k] = $PSBoundParameters[$k] }
    $params['Full'] = $true
    $params['Auto'] = $true
    if ($PSBoundParameters.ContainsKey('WhatIf') -or $DryRun -or $WhatIfPreference -or $PSCmdlet.ShouldProcess('Sistem', 'guncelle-full')) {
        guncelle @params
    }
}

function global:Invoke-ArsenikCliProcess {
    [CmdletBinding()]
    param(
        [string]$FilePath,
        [string[]]$ArgumentList,
        [int]$TimeoutSeconds = 180
    )
    $pinfo = New-Object System.Diagnostics.ProcessStartInfo
    $pinfo.FileName = $FilePath
    $pinfo.Arguments = (($ArgumentList | ForEach-Object { Format-ArsenikCliArgument -Value $_ }) -join ' ')
    $pinfo.RedirectStandardOutput = $true
    $pinfo.RedirectStandardError = $true
    $pinfo.UseShellExecute = $false
    $pinfo.CreateNoWindow = $true
    $pinfo.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $pinfo.StandardErrorEncoding = [System.Text.UTF8Encoding]::new($false)

    $proc = [System.Diagnostics.Process]::Start($pinfo)
    $timedOut = $false
    $exitCode = -1
    $outText = ''
    $errText = ''

    try {
        $outTask = $proc.StandardOutput.ReadToEndAsync()
        $errTask = $proc.StandardError.ReadToEndAsync()

        if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
            $timedOut = $true
            try {
                & taskkill.exe /T /F /PID $proc.Id 2>$null | Out-Null
            } catch { $null = $_ }
            try {
                if (-not $proc.HasExited) { $proc.Kill() }
            } catch { $null = $_ }
        } else {
            $exitCode = $proc.ExitCode
        }

        if ($timedOut) {
            $outText = try { if ($outTask.Wait(400)) { $outTask.Result } else { '' } } catch { '' }
            $errText = try { if ($errTask.Wait(400)) { $errTask.Result } else { '' } } catch { '' }
        } else {
            $outText = try { $outTask.GetAwaiter().GetResult() } catch { '' }
            $errText = try { $errTask.GetAwaiter().GetResult() } catch { '' }
        }
    } finally {
        if ($proc) { $proc.Dispose() }
    }

    $combinedLog = ($outText + "`n" + $errText).Trim()
    $cleanDiagLog = Remove-ArsenikAnsiAndSpinner -Text $combinedLog

    $diag = 'Basarili'
    if ($timedOut) {
        $diag = "Network / API Timeout (Surec ${TimeoutSeconds}s icinde tamamlanamadi)"
    } elseif ($exitCode -ne 0) {
        if ($cleanDiagLog -match '(?i)EACCES|EPERM|Access is denied|PermissionError|requires administrative|yetki' -or $exitCode -in @(5, 740)) {
            $diag = 'Elevation Required (UAC)'
        } elseif ($cleanDiagLog -match '(?i)EBUSY|used by another process|os error 32|locked|kilitli|in use') {
            $diag = 'Process Locked / In Use'
        } elseif ($cleanDiagLog -match '(?i)ETIMEDOUT|ECONNREFUSED|timeout|timed out|Connection reset|WebException') {
            $diag = 'Network / API Timeout'
        } else {
            $diag = "Exit Code: $exitCode"
        }
    }

    return [PSCustomObject]@{
        ExitCode    = $exitCode
        TimedOut    = $timedOut
        Output      = $outText
        Error       = $errText
        CombinedLog = $combinedLog
        Diagnostic  = $diag
    }
}

function global:Invoke-ArsenikDeElevatedCliProcess {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,
        [string[]]$ArgumentList = @(),
        [int]$TimeoutSeconds = 180
    )

    $runId = [Guid]::NewGuid().ToString('N')
    $tempRoot = if (-not [string]::IsNullOrWhiteSpace($env:TEMP)) { $env:TEMP } else { [System.IO.Path]::GetTempPath() }
    $cmdFile  = Join-Path $tempRoot "arsenik_de_${runId}.cmd"
    $outFile  = Join-Path $tempRoot "arsenik_de_${runId}.out"
    $errFile  = Join-Path $tempRoot "arsenik_de_${runId}.err"
    $doneTmp  = Join-Path $tempRoot "arsenik_de_${runId}.done.tmp"
    $doneFile = Join-Path $tempRoot "arsenik_de_${runId}.done"

    $escapeBatchArg = {
        param([string]$Val)
        $crt = Format-ArsenikCliArgument -Value $Val
        if ($crt -notmatch '^"' -and $crt -match '[&|<>^()%!]') {
            $crt = '"' + $crt + '"'
        }
        return $crt.Replace('%', '%%')
    }

    $hasComplexQuotes = $false
    foreach ($a in @($ArgumentList)) {
        if ($null -ne $a -and ($a.Contains('"') -or $a.Contains("`n") -or $a.Contains("`r"))) {
            $hasComplexQuotes = $true
            break
        }
    }

    if ($hasComplexQuotes) {
        $psHost = (Get-Process -Id $PID).Path
        if (-not $psHost -or [System.IO.Path]::GetFileName($psHost) -notin @('pwsh.exe', 'powershell.exe')) {
            $psHost = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
        }
        $payloadObj = [PSCustomObject]@{ FilePath = $FilePath; ArgumentList = @($ArgumentList) } | ConvertTo-Json -Compress -Depth 4
        $payloadB64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($payloadObj))
        $psScript = '$p = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(''' + $payloadB64 + ''')) | ConvertFrom-Json; $a = @($p.ArgumentList); & $p.FilePath @a; exit $LASTEXITCODE'
        $encCmd = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($psScript))
        $invLine = ('"{0}" -NoLogo -NoProfile -NonInteractive -EncodedCommand {1}' -f $psHost.Replace('%', '%%'), $encCmd)
    } else {
        $exePart = & $escapeBatchArg $FilePath
        $argParts = @($ArgumentList | ForEach-Object { & $escapeBatchArg ([string]$_) })
        $invLine = if ($argParts.Count -gt 0) { $exePart + ' ' + ($argParts -join ' ') } else { $exePart }
    }

    $outEsc = $outFile.Replace('%', '%%')
    $errEsc = $errFile.Replace('%', '%%')
    $doneTmpEsc = $doneTmp.Replace('%', '%%')
    $doneEsc = $doneFile.Replace('%', '%%')

    $cmdLines = @(
        '@echo off'
        'setlocal DisableDelayedExpansion'
        'chcp 65001 >nul'
        ('{0} > "{1}" 2> "{2}"' -f $invLine, $outEsc, $errEsc)
        ('(echo %ERRORLEVEL%)> "{0}"' -f $doneTmpEsc)
        ('move /y "{0}" "{1}" >nul' -f $doneTmpEsc, $doneEsc)
    )
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($cmdFile, (($cmdLines -join "`r`n") + "`r`n"), $utf8NoBom)

    if (-not ('ArsenikDeElevateTokenLauncher' -as [type])) {
        $deElevTypeDef = @'
using System;
using System.Diagnostics;
using System.Runtime.InteropServices;

public static class ArsenikDeElevateTokenLauncher {
    [StructLayout(LayoutKind.Sequential)]
    private struct STARTUPINFO {
        public int cb;
        public string lpReserved;
        public string lpDesktop;
        public string lpTitle;
        public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
        public short wShowWindow, cbReserved2;
        public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct PROCESS_INFORMATION {
        public IntPtr hProcess, hThread;
        public int dwProcessId, dwThreadId;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr OpenProcess(uint dwDesiredAccess, bool bInheritHandle, int dwProcessId);
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool OpenProcessToken(IntPtr ProcessHandle, uint DesiredAccess, out IntPtr TokenHandle);
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool GetTokenInformation(IntPtr TokenHandle, int TokenInformationClass, out int TokenInformation, int TokenInformationLength, out int ReturnLength);
    [DllImport("advapi32.dll", SetLastError = true)]
    private static extern bool DuplicateTokenEx(IntPtr hExistingToken, uint dwDesiredAccess, IntPtr lpTokenAttributes, int ImpersonationLevel, int TokenType, out IntPtr phNewToken);
    [DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    private static extern bool CreateProcessWithTokenW(IntPtr hToken, int dwLogonFlags, string lpApplicationName, string lpCommandLine, int dwCreationFlags, IntPtr lpEnvironment, string lpCurrentDirectory, ref STARTUPINFO lpStartupInfo, out PROCESS_INFORMATION lpProcessInformation);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool CloseHandle(IntPtr hObject);

    public static int StartWithExplorerToken(string commandLine) {
        Process[] procs = Process.GetProcessesByName("explorer");
        if (procs == null || procs.Length == 0) {
            throw new InvalidOperationException("No active explorer.exe process found.");
        }
        int mySession = Process.GetCurrentProcess().SessionId;
        Process exp = null;
        foreach (Process p in procs) {
            if (p.SessionId == mySession) {
                exp = p;
                break;
            }
        }
        if (exp == null) exp = procs[0];

        IntPtr hProc = IntPtr.Zero;
        IntPtr hTok = IntPtr.Zero;
        IntPtr hDup = IntPtr.Zero;
        PROCESS_INFORMATION pi = new PROCESS_INFORMATION();
        try {
            hProc = OpenProcess(0x0400, false, exp.Id); // PROCESS_QUERY_INFORMATION
            if (hProc == IntPtr.Zero) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            if (!OpenProcessToken(hProc, 0x000A, out hTok)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error()); // TOKEN_DUPLICATE|TOKEN_QUERY
            int tokenElevated = 0;
            int retLen = 0;
            if (GetTokenInformation(hTok, 20, out tokenElevated, 4, out retLen) && tokenElevated != 0) {
                throw new InvalidOperationException("explorer.exe token is already elevated.");
            }
            if (!DuplicateTokenEx(hTok, 0x018B, IntPtr.Zero, 2, 1, out hDup)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error()); // TOKEN_QUERY|TOKEN_DUPLICATE|TOKEN_ASSIGN_PRIMARY|TOKEN_ADJUST_DEFAULT|TOKEN_ADJUST_SESSIONID
            STARTUPINFO si = new STARTUPINFO();
            si.cb = Marshal.SizeOf(si);
            if (!CreateProcessWithTokenW(hDup, 0, null, commandLine, 0x08000000, IntPtr.Zero, null, ref si, out pi)) { // CREATE_NO_WINDOW
                throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            }
            return pi.dwProcessId;
        } finally {
            if (pi.hThread != IntPtr.Zero) CloseHandle(pi.hThread);
            if (pi.hProcess != IntPtr.Zero) CloseHandle(pi.hProcess);
            if (hDup != IntPtr.Zero) CloseHandle(hDup);
            if (hTok != IntPtr.Zero) CloseHandle(hTok);
            if (hProc != IntPtr.Zero) CloseHandle(hProc);
        }
    }
}
'@
        Add-Type -TypeDefinition $deElevTypeDef -ErrorAction Stop
    }

    $cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'
    if (-not (Test-Path -LiteralPath $cmdExe -PathType Leaf)) {
        $cc = Get-Command cmd.exe -ErrorAction SilentlyContinue
        $cmdExe = if ($cc -and $cc.Source) { $cc.Source } else { 'cmd.exe' }
    }
    $explorerCmdLine = if ($cmdFile.Contains(' ')) {
        '"{0}" /d /c ""{1}""' -f $cmdExe, $cmdFile
    } else {
        '"{0}" /d /c "{1}"' -f $cmdExe, $cmdFile
    }

    $proc = $null
    $launchedPid = 0
    $usedExplorerToken = $false
    $timedOut = $false
    $exitCode = -1
    $outText = ''
    $errText = ''
    $runasFailedEarly = $false
    $runasOut = ''
    $runasErr = ''

    $readTextSafe = {
        param([string]$Path)
        if (-not [System.IO.File]::Exists($Path)) { return '' }
        for ($r = 0; $r -lt 6; $r++) {
            try {
                $fs = [System.IO.FileStream]::new($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
                try {
                    $sr = [System.IO.StreamReader]::new($fs, $utf8NoBom, $true)
                    try {
                        return $sr.ReadToEnd()
                    } finally {
                        $sr.Dispose()
                    }
                } finally {
                    $fs.Dispose()
                }
            } catch {
                Start-Sleep -Milliseconds 35
            }
        }
        return ''
    }

    try {
        try {
            $launchedPid = [ArsenikDeElevateTokenLauncher]::StartWithExplorerToken($explorerCmdLine)
            if ($launchedPid -gt 0) {
                $usedExplorerToken = $true
            }
        } catch {
            $launchedPid = 0
            $usedExplorerToken = $false
        }

        if ($usedExplorerToken) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $expExitedAtMs = [double]-1.0
            $doneFound = $false

            while ($sw.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
                if ([System.IO.File]::Exists($doneFile)) {
                    $doneFound = $true
                    break
                }
                $childAlive = $false
                try {
                    $null = Get-Process -Id $launchedPid -ErrorAction Stop
                    $childAlive = $true
                } catch {
                    $childAlive = $false
                }
                if (-not $childAlive) {
                    if ($expExitedAtMs -lt 0) {
                        $expExitedAtMs = $sw.Elapsed.TotalMilliseconds
                    } elseif (($sw.Elapsed.TotalMilliseconds - $expExitedAtMs) -ge 500) {
                        break
                    }
                }
                Start-Sleep -Milliseconds 50
            }

            if (-not $doneFound -and [System.IO.File]::Exists($doneFile)) {
                $doneFound = $true
            }

            if ($doneFound) {
                $rawDone = & $readTextSafe $doneFile
                [int]$parsedCode = -1
                if (-not [int]::TryParse($rawDone.Trim(), [ref]$parsedCode)) {
                    $parsedCode = -1
                }
                $exitCode = $parsedCode
                $outText = & $readTextSafe $outFile
                $errText = & $readTextSafe $errFile
            } else {
                $childStillRunning = $false
                try {
                    $null = Get-Process -Id $launchedPid -ErrorAction Stop
                    $childStillRunning = $true
                } catch { $null = $_ }
                if ($childStillRunning -or $sw.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
                    $timedOut = $true
                    try { & taskkill.exe /T /F /PID $launchedPid 2>$null | Out-Null } catch { $null = $_ }
                    try {
                        $cimProcs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction SilentlyContinue | Where-Object {
                            $_.CommandLine -and $_.CommandLine.IndexOf($runId, [StringComparison]::OrdinalIgnoreCase) -ge 0
                        })
                        foreach ($cp in $cimProcs) {
                            try {
                                & taskkill.exe /T /F /PID $cp.ProcessId 2>$null | Out-Null
                            } catch {
                                try { Stop-Process -Id $cp.ProcessId -Force -ErrorAction SilentlyContinue } catch { $null = $_ }
                            }
                        }
                    } catch { $null = $_ }
                } else {
                    $runasFailedEarly = $true
                    $exitCode = -1
                }
                $outText = & $readTextSafe $outFile
                $errText = & $readTextSafe $errFile
            }
        } else {
            $runasCmd = Join-Path $env:SystemRoot 'System32\runas.exe'
            if (-not (Test-Path -LiteralPath $runasCmd -PathType Leaf)) {
                $rc = Get-Command runas.exe -ErrorAction SilentlyContinue
                $runasCmd = if ($rc -and $rc.Source) { $rc.Source } else { 'runas.exe' }
            }

            $pinfo = New-Object System.Diagnostics.ProcessStartInfo
            $pinfo.FileName = $runasCmd
            $pinfo.Arguments = ('/trustlevel:0x20000 "cmd.exe /c \"{0}\""' -f $cmdFile)
            $pinfo.RedirectStandardOutput = $true
            $pinfo.RedirectStandardError = $true
            $pinfo.UseShellExecute = $false
            $pinfo.CreateNoWindow = $true
            $pinfo.StandardOutputEncoding = $utf8NoBom
            $pinfo.StandardErrorEncoding = $utf8NoBom

            $proc = [System.Diagnostics.Process]::Start($pinfo)
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errTask = $proc.StandardError.ReadToEndAsync()

            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $runasNonZeroAtMs = [double]-1.0
            $doneFound = $false

            while ($sw.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
                if ([System.IO.File]::Exists($doneFile)) {
                    $doneFound = $true
                    break
                }
                if ($proc.HasExited -and $proc.ExitCode -ne 0) {
                    if ($runasNonZeroAtMs -lt 0) {
                        $runasNonZeroAtMs = $sw.Elapsed.TotalMilliseconds
                    } elseif (($sw.Elapsed.TotalMilliseconds - $runasNonZeroAtMs) -ge 500) {
                        $runasFailedEarly = $true
                        break
                    }
                }
                Start-Sleep -Milliseconds 50
            }

            if (-not $doneFound -and -not $runasFailedEarly) {
                if ([System.IO.File]::Exists($doneFile)) {
                    $doneFound = $true
                } elseif ($proc.HasExited -and $proc.ExitCode -ne 0) {
                    $runasFailedEarly = $true
                }
            }

            $runasOut = try { if ($proc.HasExited) { $outTask.GetAwaiter().GetResult() } else { '' } } catch { '' }
            $runasErr = try { if ($proc.HasExited) { $errTask.GetAwaiter().GetResult() } else { '' } } catch { '' }

            if ($doneFound) {
                $rawDone = & $readTextSafe $doneFile
                [int]$parsedCode = -1
                if (-not [int]::TryParse($rawDone.Trim(), [ref]$parsedCode)) {
                    $parsedCode = -1
                }
                $exitCode = $parsedCode
                $outText = & $readTextSafe $outFile
                $errText = & $readTextSafe $errFile
            } elseif ($runasFailedEarly) {
                $exitCode = $proc.ExitCode
                $outText = $runasOut
                $errText = $runasErr
            } else {
                $timedOut = $true
                try {
                    $cimProcs = @(Get-CimInstance -ClassName Win32_Process -ErrorAction SilentlyContinue | Where-Object {
                        $_.CommandLine -and $_.CommandLine.IndexOf($runId, [StringComparison]::OrdinalIgnoreCase) -ge 0
                    })
                    foreach ($cp in $cimProcs) {
                        try {
                            & taskkill.exe /T /F /PID $cp.ProcessId 2>$null | Out-Null
                        } catch {
                            try { Stop-Process -Id $cp.ProcessId -Force -ErrorAction SilentlyContinue } catch { $null = $_ }
                        }
                    }
                } catch { $null = $_ }
                if (-not $proc.HasExited) {
                    try { $proc.Kill() } catch { $null = $_ }
                }
                $outText = & $readTextSafe $outFile
                $errText = & $readTextSafe $errFile
            }
        }
    } finally {
        if ($proc) { $proc.Dispose() }
        foreach ($tf in @($cmdFile, $outFile, $errFile, $doneTmp, $doneFile)) {
            if ([System.IO.File]::Exists($tf)) {
                Remove-Item -LiteralPath $tf -Force -ErrorAction SilentlyContinue
            }
        }
    }

    $combinedLog = ($outText + "`n" + $errText).Trim()
    $cleanDiagLog = Remove-ArsenikAnsiAndSpinner -Text $combinedLog

    $diag = 'Basarili'
    if ($timedOut) {
        $diag = "Network / API Timeout (De-elevated surec ${TimeoutSeconds}s icinde tamamlanamadi)"
    } elseif ($runasFailedEarly) {
        $diag = "De-elevation (runas.exe) basarisiz (Exit Code: $exitCode)"
    } elseif ($exitCode -ne 0) {
        if ($cleanDiagLog -match '(?i)EACCES|EPERM|Access is denied|PermissionError|requires administrative|yetki' -or $exitCode -in @(5, 740)) {
            $diag = 'Elevation Required (UAC)'
        } elseif ($cleanDiagLog -match '(?i)EBUSY|used by another process|os error 32|locked|kilitli|in use') {
            $diag = 'Process Locked / In Use'
        } elseif ($cleanDiagLog -match '(?i)ETIMEDOUT|ECONNREFUSED|timeout|timed out|Connection reset|WebException') {
            $diag = 'Network / API Timeout'
        } else {
            $diag = "Exit Code: $exitCode"
        }
    }

    return [PSCustomObject]@{
        ExitCode          = $exitCode
        TimedOut          = $timedOut
        Output            = $outText
        Error             = $errText
        CombinedLog       = $combinedLog
        Diagnostic        = $diag
        UsedExplorerToken = $usedExplorerToken
    }
}

function global:cliguncelle {
    <#
    .SYNOPSIS
        CLI ve gelistirici paket yoneticilerini otomatik tarayip guncelleyen dayanikli motor.
    .DESCRIPTION
        npm (-g), pip/pipx, cargo, dotnet tool, uv, scoop, choco, gh extension, pnpm, bun
        ve opsiyonel PowerShell modullerini otomatik tespit eder; kilitli, yetki isteyen veya
        ag hatasi veren araclarda sureci kesmeden zaman asimi korumasiyla gunceller ve teshis raporu sunar.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [switch]$DryRun,
        [switch]$Silent,
        [switch]$Force,
        [switch]$IncludePipPackages,
        [switch]$IncludeModules,
        [string[]]$Tool = @(),
        [string[]]$Exclude = @()
    )

    $isSimulation = ($PSBoundParameters.ContainsKey('WhatIf') -and $PSBoundParameters['WhatIf']) -or $WhatIfPreference -or $DryRun
    if (-not $isSimulation) { $null = $PSCmdlet.ShouldProcess('CLI Araclari', 'Guncelle') }

    $shouldRunTool = {
        param([string[]]$Keys)
        if ($Tool -and $Tool.Count -gt 0) {
            $matchedInclude = $false
            foreach ($tItem in $Tool) {
                if ([string]::IsNullOrWhiteSpace($tItem)) { continue }
                $pat = [System.Management.Automation.WildcardPattern]::new($tItem.Trim(), [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
                foreach ($k in $Keys) {
                    if ($pat.IsMatch($k)) { $matchedInclude = $true; break }
                }
                if ($matchedInclude) { break }
            }
            if (-not $matchedInclude) { return $false }
        }
        if ($Exclude -and $Exclude.Count -gt 0) {
            foreach ($eItem in $Exclude) {
                if ([string]::IsNullOrWhiteSpace($eItem)) { continue }
                $pat = [System.Management.Automation.WildcardPattern]::new($eItem.Trim(), [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
                foreach ($k in $Keys) {
                    if ($pat.IsMatch($k)) { return $false }
                }
            }
        }
        return $true
    }

    if (-not $Silent) {
        Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   [CLI GUNCELLE] Gelistirici & Paket Yonetici CLI Araclari Motoru" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        if ($isSimulation) {
            Write-Host "  [WhatIf / DryRun Modu] Sadece tarama yapilacak, paket degisikligi uygulanmayacak.`n" -ForegroundColor DarkYellow
        }
    }

    $cliResults = [System.Collections.Generic.List[PSCustomObject]]::new()

    # Pre-resolve uv & pip & python.exe so pip DryRun can leverage uv pip list --outdated
    $pipCmd = Get-Command pip.exe, pip -ErrorAction SilentlyContinue | Select-Object -First 1
    $pipExe = if ($pipCmd) { $pipCmd.Source } else { $null }
    $resolvedPython = $null
    if ($pipExe) {
        $pipScriptsDir = Split-Path -Path $pipExe -Parent
        $pyRoot = if ($pipScriptsDir) { Split-Path -Path $pipScriptsDir -Parent } else { $null }
        if ($pyRoot) {
            $candPy = Join-Path $pyRoot 'python.exe'
            if (Test-Path -LiteralPath $candPy -PathType Leaf) { $resolvedPython = $candPy }
        }
    }
    if (-not $resolvedPython) {
        $pyCmd = Get-Command python.exe -ErrorAction SilentlyContinue | Where-Object { $_.Source -and $_.Source -notmatch 'WindowsApps\\python\.exe$' } | Select-Object -First 1
        if ($pyCmd) { $resolvedPython = $pyCmd.Source }
    }
    $uvCmd = Get-Command uv.exe, uv -ErrorAction SilentlyContinue | Select-Object -First 1
    $uvExe = if ($uvCmd) { $uvCmd.Source } else { $null }

    # 1. NPM (Global)
    if (& $shouldRunTool @('npm', 'npm (-g)')) {
        $npmCmd = Get-Command npm.cmd, npm.exe, npm -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($npmCmd) {
            if (-not $Silent) { Write-Host "  [1/10] npm (-g) paketleri taraniyor..." -ForegroundColor Cyan }
            $npmExe = $npmCmd.Source
            $getNpmFiltered = {
                param([int]$TimeoutSec)
                $lsProc = Invoke-ArsenikCliProcess -FilePath $npmExe -ArgumentList @('ls', '-g', '--depth=0', '--json') -TimeoutSeconds $TimeoutSec
                $validList = [System.Collections.Generic.List[string]]::new()
                $skippedCount = 0
                $cleanLsOut = Remove-ArsenikAnsiAndSpinner -Text $lsProc.Output
                if (-not [string]::IsNullOrWhiteSpace($cleanLsOut)) {
                    $braceIdx = $cleanLsOut.IndexOf('{')
                    if ($braceIdx -ge 0) {
                        try {
                            $lsJson = $cleanLsOut.Substring($braceIdx) | ConvertFrom-Json
                            if ($lsJson -and $null -ne $lsJson.dependencies) {
                                foreach ($prop in $lsJson.dependencies.PSObject.Properties) {
                                    $dep = $prop.Value
                                    $isExtraneous = ($null -ne $dep) -and ($null -ne $dep.PSObject.Properties['extraneous']) -and ([bool]$dep.extraneous -eq $true)
                                    $hasBadResolved = ($null -ne $dep) -and ($null -ne $dep.PSObject.Properties['resolved']) -and ([string]$dep.resolved -match '^(?i)(file:|git\+|http)')
                                    $verStr = if (($null -ne $dep) -and ($null -ne $dep.PSObject.Properties['version'])) { [string]$dep.version } else { '' }
                                    $hasValidSemver = (-not [string]::IsNullOrWhiteSpace($verStr)) -and ($verStr -match '^\d+\.\d+\.\d+')
                                    if ($null -eq $dep -or $isExtraneous -or $hasBadResolved -or -not $hasValidSemver) {
                                        $skippedCount++
                                    } else {
                                        $validList.Add([string]$prop.Name)
                                    }
                                }
                            }
                        } catch { $null = $_ }
                    }
                }
                return [PSCustomObject]@{ Valid = $validList; Skipped = $skippedCount }
            }

            if ($isSimulation) {
                $scanProc = Invoke-ArsenikCliProcess -FilePath $npmExe -ArgumentList @('-g', 'outdated', '--json') -TimeoutSeconds 4
                $cleanOut = Remove-ArsenikAnsiAndSpinner -Text $scanProc.Output
                $cleanLog = Remove-ArsenikAnsiAndSpinner -Text $scanProc.CombinedLog
                $outdatedCount = 0
                $hasRegistryErr = $false
                if ($cleanOut -and $cleanOut.Trim().StartsWith('{')) {
                    try {
                        $json = $cleanOut | ConvertFrom-Json
                        if ($json) {
                            if ($null -ne $json.PSObject.Properties['error']) {
                                $hasRegistryErr = $true
                            } else {
                                $outdatedCount = @($json.PSObject.Properties).Count
                            }
                        }
                    } catch { $null = $_ }
                }
                if ($cleanLog -match '(?i)ENOVERSIONS|E404|EUNSUPPORTEDPROTOCOL|EINVALIDTAGNAME') {
                    $hasRegistryErr = $true
                }

                if ($scanProc.TimedOut) {
                    $rowStatus = 'Tarama Siniri (4s)'
                    $rowAction = 'npm -g outdated (4s siniri)'
                    $rowDiag   = 'Tarama Siniri (4s)'
                } elseif ($hasRegistryErr) {
                    $lsInfo = & $getNpmFiltered 3
                    $rowStatus = 'Kismi Tarama'
                    $rowAction = "npm ls -g ($($lsInfo.Valid.Count) gecerli, $($lsInfo.Skipped) dislandi)"
                    $rowDiag   = 'Kismi Tarama (ENOVERSIONS / kisitli paket)'
                } elseif ($outdatedCount -gt 0) {
                    $rowStatus = 'Guncelleme Var'
                    $rowAction = "npm -g outdated ($outdatedCount paket)"
                    $rowDiag   = 'Basarili'
                } else {
                    $rowStatus = 'Guncel'
                    $rowAction = 'npm -g outdated (0 paket)'
                    $rowDiag   = 'Basarili'
                }
                if (-not $Silent) { Write-Host "     -> npm: $rowStatus" -ForegroundColor $(if ($rowStatus -eq 'Guncel') { 'Green' } else { 'Yellow' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'npm (-g)'
                    Status     = $rowStatus
                    Action     = $rowAction
                    Diagnostic = $rowDiag
                })
            } else {
                $lsInfo = & $getNpmFiltered 15
                $validNpmPkgs = @($lsInfo.Valid)
                $skippedLocalInvalid = $lsInfo.Skipped
                if (-not $Silent) { Write-Host "     -> npm paketleri guncelleniyor (npm update -g)..." -ForegroundColor Yellow }

                if ($validNpmPkgs.Count -eq 0) {
                    $upArgs = @('update', '-g')
                    if ($Force) { $upArgs += '--force' }
                    $procRes = Invoke-ArsenikCliProcess -FilePath $npmExe -ArgumentList $upArgs -TimeoutSeconds 90
                    $isOk = ($procRes.ExitCode -eq 0)
                    $diagMsg = if ($isOk -and $skippedLocalInvalid -gt 0) { "Basarili ($skippedLocalInvalid yerel/surumsuz atlandi)" } else { $procRes.Diagnostic }
                    if (-not $Silent) { Write-Host ("     -> " + $(if ($isOk) { "[OK] npm paketleri guncellendi." } else { "[!] npm: $diagMsg" })) -ForegroundColor $(if ($isOk) { 'Green' } else { 'Yellow' }) }
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'npm (-g)'
                        Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                        Action     = 'npm update -g'
                        Diagnostic = $diagMsg
                    })
                } else {
                    $npmState = @{
                        Ok           = 0
                        Unresolvable = 0
                        Locked       = 0
                        HardFail     = 0
                        LockedNames  = [System.Collections.Generic.List[string]]::new()
                        FailedNames  = [System.Collections.Generic.List[string]]::new()
                    }

                    $runNpmBatch = {
                        param([string[]]$Batch)
                        if (-not $Batch -or $Batch.Count -eq 0) { return }
                        $bArgs = @('update', '-g', '--no-audit', '--no-fund') + $Batch
                        if ($Force) { $bArgs += '--force' }
                        $bRes = Invoke-ArsenikCliProcess -FilePath $npmExe -ArgumentList $bArgs -TimeoutSeconds 60
                        $bLog = Remove-ArsenikAnsiAndSpinner -Text $bRes.CombinedLog

                        if ($bRes.ExitCode -eq 0) {
                            $npmState.Ok += $Batch.Count
                            return
                        }

                        if ($Batch.Count -gt 1 -and ($bRes.TimedOut -or ($bLog -match '(?i)ENOVERSIONS|E404|EUNSUPPORTEDPROTOCOL|EINVALIDTAGNAME|EBUSY|EPERM|ENOTEMPTY|EACCES|ETARGET|ERESOLVE'))) {
                            $mid = [int][math]::Floor($Batch.Count / 2)
                            $left  = @($Batch[0..($mid - 1)])
                            $right = @($Batch[$mid..($Batch.Count - 1)])
                            & $runNpmBatch -Batch $left
                            & $runNpmBatch -Batch $right
                            return
                        }

                        if ($Batch.Count -eq 1) {
                            $pkgOne = $Batch[0]
                            if ((-not $bRes.TimedOut) -and ($bLog -match '(?i)ENOVERSIONS|E404|EUNSUPPORTEDPROTOCOL|EINVALIDTAGNAME|ETARGET')) {
                                $npmState.Unresolvable++
                            } elseif ((-not $bRes.TimedOut) -and ($bLog -match '(?i)EBUSY|EPERM|ENOTEMPTY|EACCES')) {
                                $npmState.Locked++
                                $npmState.LockedNames.Add($pkgOne)
                            } else {
                                $npmState.HardFail++
                                $npmState.FailedNames.Add($pkgOne)
                            }
                            return
                        }

                        $npmState.HardFail += $Batch.Count
                    }

                    $chunkSize = 6
                    for ($ci = 0; $ci -lt $validNpmPkgs.Count; $ci += $chunkSize) {
                        $endIdx = [math]::Min($ci + $chunkSize - 1, $validNpmPkgs.Count - 1)
                        $chunk = @($validNpmPkgs[$ci..$endIdx])
                        & $runNpmBatch -Batch $chunk
                    }

                    $totalSkipped = $skippedLocalInvalid + $npmState.Unresolvable
                    if ($npmState.HardFail -gt 0) {
                        $npmStatus = 'Basarisiz'
                        $npmAction = 'npm update -g (izole)'
                        $npmDiag   = "Kismi hata ($($npmState.Ok) guncel, $($npmState.HardFail) basarisiz, $($npmState.Locked) kilitli, $totalSkipped atlandi)"
                    } elseif ($npmState.Locked -gt 0) {
                        $npmStatus = 'Kilitli (Aktif surec)'
                        $npmAction = 'npm update -g (izole)'
                        $npmDiag   = "Acik Node/MCP kilitli: $($npmState.LockedNames -join ', ') ($($npmState.Ok) guncel, $totalSkipped atlandi)"
                    } else {
                        $npmStatus = 'Basarili'
                        $npmAction = if ($npmState.Unresolvable -gt 0) { 'npm update -g (izole)' } else { 'npm update -g' }
                        $npmDiag   = if ($totalSkipped -gt 0) { "Basarili ($($npmState.Ok) guncel, $totalSkipped unresolvable/yerel atlandi)" } else { 'Basarili' }
                    }

                    if (-not $Silent) { Write-Host ("     -> " + $(if ($npmStatus -eq 'Basarili') { "[OK] npm: $npmDiag" } else { "[!] npm ($npmStatus): $npmDiag" })) -ForegroundColor $(if ($npmStatus -eq 'Basarili') { 'Green' } else { 'Yellow' }) }
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'npm (-g)'
                        Status     = $npmStatus
                        Action     = $npmAction
                        Diagnostic = $npmDiag
                    })
                }
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'npm (-g)'
                Status     = 'Atlandi'
                Action     = 'npm bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 2. PIP / PIPX (Python)
    if (& $shouldRunTool @('pip')) {
        if ($pipExe) {
            if (-not $Silent) { Write-Host "  [2/10] pip paketleri taraniyor..." -ForegroundColor Cyan }
            if ($isSimulation) {
                $scanProc = if ($uvExe -and $resolvedPython) {
                    Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('pip', 'list', '--outdated', '--python', $resolvedPython, '--format=json') -TimeoutSeconds 5
                } else {
                    Invoke-ArsenikCliProcess -FilePath $pipExe -ArgumentList @('list', '--outdated', '--format=json') -TimeoutSeconds 5
                }
                $cleanPipOut = Remove-ArsenikAnsiAndSpinner -Text $scanProc.Output
                $outdatedCount = 0
                $arrIdx = $cleanPipOut.IndexOf('[')
                if ($arrIdx -ge 0) {
                    try {
                        $json = $cleanPipOut.Substring($arrIdx) | ConvertFrom-Json
                        if ($json) { $outdatedCount = @($json).Count }
                    } catch { $null = $_ }
                }
                if ($scanProc.TimedOut) {
                    $rowStatus = 'Tarama Siniri (5s)'
                    $rowAction = 'pip list --outdated (5s siniri)'
                    $rowDiag   = 'Tarama Siniri (5s)'
                } else {
                    $rowStatus = if ($outdatedCount -gt 0) { 'Guncelleme Var' } else { 'Guncel' }
                    $rowAction = if ($uvExe -and $resolvedPython) { "uv pip list --outdated ($outdatedCount paket)" } else { "pip list --outdated ($outdatedCount paket)" }
                    $rowDiag   = 'Basarili'
                }
                if (-not $Silent) { Write-Host ("     -> pip: " + $(if ($scanProc.TimedOut) { 'Tarama Siniri (5s)' } elseif ($outdatedCount -gt 0) { "Guncelleme Var ($outdatedCount paket)" } else { 'Guncel' })) -ForegroundColor $(if ($outdatedCount -gt 0 -or $scanProc.TimedOut) { 'Yellow' } else { 'Green' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'pip'
                    Status     = $rowStatus
                    Action     = $rowAction
                    Diagnostic = $rowDiag
                })
            } else {
                # Guard uv upgrade strictly to pip-managed uv
                $isUvPipManaged = $false
                if ($uvExe) {
                    if ($uvExe -match '(?i)\\Python[^\\]*\\Scripts\\uv\.exe$') {
                        $isUvPipManaged = $true
                    } else {
                        $showUv = Invoke-ArsenikCliProcess -FilePath $pipExe -ArgumentList @('show', 'uv') -TimeoutSeconds 10
                        if ($showUv.ExitCode -eq 0) { $isUvPipManaged = $true }
                    }
                }
                $pipTargets = @('pip')
                if ($isUvPipManaged) { $pipTargets += 'uv' }

                if (-not $Silent) { Write-Host ("     -> pip motoru guncelleniyor ({0})..." -f ($pipTargets -join ', ')) -ForegroundColor Yellow }
                $procRes = if ($resolvedPython) {
                    Invoke-ArsenikCliProcess -FilePath $resolvedPython -ArgumentList (@('-m', 'pip', 'install', '--upgrade') + $pipTargets) -TimeoutSeconds 180
                } else {
                    Invoke-ArsenikCliProcess -FilePath $pipExe -ArgumentList (@('install', '--upgrade') + $pipTargets) -TimeoutSeconds 180
                }
                $isOk = ($procRes.ExitCode -eq 0)
                $actionStr = 'pip install --upgrade ' + ($pipTargets -join ' ')
                $diagStr = $procRes.Diagnostic

                if ($isOk -and $IncludePipPackages) {
                    $outdatedList = @()
                    $listProc = if ($uvExe -and $resolvedPython) {
                        Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('pip', 'list', '--outdated', '--python', $resolvedPython, '--format=json') -TimeoutSeconds 30
                    } elseif ($resolvedPython) {
                        Invoke-ArsenikCliProcess -FilePath $resolvedPython -ArgumentList @('-m', 'pip', 'list', '--outdated', '--format=json') -TimeoutSeconds 60
                    } else {
                        Invoke-ArsenikCliProcess -FilePath $pipExe -ArgumentList @('list', '--outdated', '--format=json') -TimeoutSeconds 60
                    }
                    $cleanListOut = Remove-ArsenikAnsiAndSpinner -Text $listProc.Output
                    $arrIdx = $cleanListOut.IndexOf('[')
                    if ($arrIdx -ge 0) {
                        try {
                            $parsed = $cleanListOut.Substring($arrIdx) | ConvertFrom-Json
                            $outdatedList = @($parsed | ForEach-Object { [string]$_.name } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -notin @('pip', 'uv') })
                        } catch { $null = $_ }
                    }
                    if ($outdatedList.Count -gt 0) {
                        $pkgUpRes = if ($uvExe -and $resolvedPython) {
                            Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList (@('pip', 'install', '--python', $resolvedPython, '--upgrade') + $outdatedList) -TimeoutSeconds 300
                        } elseif ($resolvedPython) {
                            Invoke-ArsenikCliProcess -FilePath $resolvedPython -ArgumentList (@('-m', 'pip', 'install', '--upgrade') + $outdatedList) -TimeoutSeconds 300
                        } else {
                            Invoke-ArsenikCliProcess -FilePath $pipExe -ArgumentList (@('install', '--upgrade') + $outdatedList) -TimeoutSeconds 300
                        }
                        if ($pkgUpRes.ExitCode -ne 0) {
                            $isOk = $false
                            $diagStr = "pip/uv ok; paket guncelleme: $($pkgUpRes.Diagnostic)"
                        } else {
                            $diagStr = "Basarili ($($outdatedList.Count) ek paket guncellendi)"
                        }
                        $actionStr = "$actionStr (+$($outdatedList.Count) paket)"
                    }
                }

                if (-not $Silent) { Write-Host ("     -> " + $(if ($isOk) { "[OK] pip guncellendi." } else { "[!] pip: " + $diagStr })) -ForegroundColor $(if ($isOk) { 'Green' } else { 'Yellow' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'pip'
                    Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                    Action     = $actionStr
                    Diagnostic = $diagStr
                })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'pip'
                Status     = 'Atlandi'
                Action     = 'pip bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # pipx
    if (& $shouldRunTool @('pipx')) {
        $pipxCmd = Get-Command pipx.exe, pipx -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($pipxCmd) {
            $pipxExe = $pipxCmd.Source
            if ($isSimulation) {
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'pipx'
                    Status     = 'Guncel'
                    Action     = 'pipx list'
                    Diagnostic = 'Basarili'
                })
            } else {
                $procRes = Invoke-ArsenikCliProcess -FilePath $pipxExe -ArgumentList @('upgrade-all') -TimeoutSeconds 180
                $isOk = ($procRes.ExitCode -eq 0)
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'pipx'
                    Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                    Action     = 'pipx upgrade-all'
                    Diagnostic = $procRes.Diagnostic
                })
            }
        }
    }

    # 3. Cargo (Rust)
    if (& $shouldRunTool @('cargo')) {
        $cargoCmd = Get-Command cargo.exe, cargo -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cargoCmd) {
            if (-not $Silent) { Write-Host "  [3/10] cargo paketleri denetleniyor..." -ForegroundColor Cyan }
            $cargoExe = $cargoCmd.Source
            $cargoUpdateCmd = Get-Command cargo-install-update.exe, cargo-install-update -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cargoUpdateCmd) {
                if ($isSimulation) {
                    if (-not $Silent) { Write-Host "     -> cargo: cargo install-update simule edildi." -ForegroundColor Green }
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'cargo'
                        Status     = 'Guncel'
                        Action     = 'cargo install-update -l'
                        Diagnostic = 'Basarili'
                    })
                } else {
                    $procRes = Invoke-ArsenikCliProcess -FilePath $cargoExe -ArgumentList @('install-update', '-a') -TimeoutSeconds 180
                    $isOk = ($procRes.ExitCode -eq 0)
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'cargo'
                        Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                        Action     = 'cargo install-update -a'
                        Diagnostic = $procRes.Diagnostic
                    })
                }
            } else {
                if (-not $Silent) { Write-Host "     -> cargo kurulu, ancak cargo-install-update eklentisi yok." -ForegroundColor DarkGray }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'cargo'
                    Status     = 'Guncel'
                    Action     = 'cargo kurulu (cargo-install-update opsiyonel)'
                    Diagnostic = 'Basarili'
                })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'cargo'
                Status     = 'Atlandi'
                Action     = 'cargo bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 4. Dotnet Tool
    if (& $shouldRunTool @('dotnet', 'dotnet tool')) {
        $dotnetCmd = Get-Command dotnet.exe, dotnet -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($dotnetCmd) {
            if (-not $Silent) { Write-Host "  [4/10] dotnet tool bilesenleri taraniyor..." -ForegroundColor Cyan }
            $dotnetExe = $dotnetCmd.Source
            $dotnetTimeout = if ($isSimulation) { 3 } else { 15 }
            $chkProc = Invoke-ArsenikCliProcess -FilePath $dotnetExe -ArgumentList @('tool', 'list', '-g') -TimeoutSeconds $dotnetTimeout
            $cleanDotnetLog = Remove-ArsenikAnsiAndSpinner -Text $chkProc.CombinedLog
            if ($chkProc.TimedOut) {
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'dotnet tool'
                    Status     = if ($isSimulation) { 'Tarama Siniri (3s)' } else { 'Basarisiz' }
                    Action     = 'dotnet tool list -g'
                    Diagnostic = $chkProc.Diagnostic
                })
            } elseif ($cleanDotnetLog -match 'No .NET SDKs were found') {
                if (-not $Silent) { Write-Host "     -> dotnet: Sadece .NET Runtime kurulu (SDK bulunamadi)." -ForegroundColor DarkGray }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'dotnet tool'
                    Status     = 'Atlandi'
                    Action     = 'Sadece Runtime mevcut'
                    Diagnostic = 'Tool Not In PATH (SDK Eksik)'
                })
            } else {
                if ($isSimulation) {
                    if (-not $Silent) { Write-Host "     -> dotnet tool list -g tamamlandi." -ForegroundColor Green }
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'dotnet tool'
                        Status     = 'Guncel'
                        Action     = 'dotnet tool list -g'
                        Diagnostic = 'Basarili'
                    })
                } else {
                    $procRes = Invoke-ArsenikCliProcess -FilePath $dotnetExe -ArgumentList @('tool', 'update', '-g', '--all') -TimeoutSeconds 180
                    $isOk = ($procRes.ExitCode -eq 0)
                    if (-not $Silent) { Write-Host ("     -> " + $(if ($isOk) { "[OK] dotnet global tools guncellendi." } else { "[!] dotnet tool: " + $procRes.Diagnostic })) -ForegroundColor $(if ($isOk) { 'Green' } else { 'Yellow' }) }
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'dotnet tool'
                        Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                        Action     = 'dotnet tool update -g --all'
                        Diagnostic = $procRes.Diagnostic
                    })
                }
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'dotnet tool'
                Status     = 'Atlandi'
                Action     = 'dotnet bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 5. UV (Fast Python Packaging)
    if (& $shouldRunTool @('uv')) {
        if ($uvExe) {
            if (-not $Silent) { Write-Host "  [5/10] uv araclari taraniyor..." -ForegroundColor Cyan }
            if ($isSimulation) {
                $scanProc = Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('tool', 'list') -TimeoutSeconds 3
                if (-not $Silent) { Write-Host ("     -> uv: " + $(if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'tool listesi tarandi.' })) -ForegroundColor $(if ($scanProc.TimedOut) { 'Yellow' } else { 'Green' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'uv'
                    Status     = if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'Guncel' }
                    Action     = 'uv tool list'
                    Diagnostic = if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'Basarili' }
                })
            } else {
                if (-not $Silent) { Write-Host "     -> uv araclari ve motor denetleniyor..." -ForegroundColor Yellow }
                $upTools = Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('tool', 'upgrade', '--all') -TimeoutSeconds 180
                $cleanUpToolsLog = Remove-ArsenikAnsiAndSpinner -Text $upTools.CombinedLog

                $toolsOk = ($upTools.ExitCode -eq 0)
                $lockedTools = [System.Collections.Generic.List[string]]::new()
                $failedTools = [System.Collections.Generic.List[string]]::new()
                $upgradedCount = 0

                if (-not $toolsOk -and ($cleanUpToolsLog -match '(?i)os error 32|being used by another process')) {
                    $listProc = Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('tool', 'list') -TimeoutSeconds 10
                    $cleanList = Remove-ArsenikAnsiAndSpinner -Text $listProc.Output
                    $toolNames = [System.Collections.Generic.List[string]]::new()
                    foreach ($line in ($cleanList -split "`r?`n")) {
                        if ($line -cmatch '^([A-Za-z0-9._-]+)\s+v\S+') {
                            $toolNames.Add($Matches[1])
                        }
                    }
                    foreach ($tn in $toolNames) {
                        $tRes = Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('tool', 'upgrade', $tn) -TimeoutSeconds 60
                        $tLog = Remove-ArsenikAnsiAndSpinner -Text $tRes.CombinedLog
                        if ($tRes.ExitCode -eq 0) {
                            $upgradedCount++
                        } elseif ((-not $tRes.TimedOut) -and ($tLog -match '(?i)os error 32|being used by another process')) {
                            $lockedTools.Add($tn)
                        } else {
                            $failedTools.Add($tn)
                        }
                    }
                    $toolsOk = ($failedTools.Count -eq 0)
                }

                $upSelf = Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('self', 'update') -TimeoutSeconds 60
                $cleanSelfLog = Remove-ArsenikAnsiAndSpinner -Text $upSelf.CombinedLog
                $selfManagedByPip = ($upSelf.ExitCode -eq 2 -and $cleanSelfLog -match '(?i)Self-update is only available for uv binaries installed via the standalone installation scripts')
                $selfOk = ($upSelf.ExitCode -eq 0 -or $selfManagedByPip)

                $overallOk = ($toolsOk -and $selfOk)
                if ($lockedTools.Count -gt 0 -and $failedTools.Count -eq 0 -and $selfOk) {
                    $rowStatus = 'Kilitli (Aktif surec)'
                    $rowDiag = "Acik MCP/surec kilitli: $($lockedTools -join ', ') ($upgradedCount diger arac guncel)"
                } elseif ($overallOk) {
                    $rowStatus = 'Basarili'
                    $rowDiag = if ($selfManagedByPip) { 'Basarili (uv pip ile yonetiliyor)' } else { 'Basarili' }
                } else {
                    $rowStatus = 'Basarisiz'
                    if (-not $toolsOk) {
                        $rowDiag = if ($failedTools.Count -gt 0) { "Basarisiz araclar: $($failedTools -join ', ')" } else { $upTools.Diagnostic }
                    } else {
                        $rowDiag = "uv self update: $($upSelf.Diagnostic)"
                    }
                }

                if (-not $Silent) { Write-Host ("     -> " + $(if ($rowStatus -eq 'Basarili') { "[OK] uv: $rowDiag" } else { "[!] uv ($rowStatus): $rowDiag" })) -ForegroundColor $(if ($rowStatus -eq 'Basarili') { 'Green' } else { 'Yellow' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'uv'
                    Status     = $rowStatus
                    Action     = if ($selfManagedByPip) { 'uv tool upgrade --all (pip-uv)' } else { 'uv tool upgrade --all & uv self update' }
                    Diagnostic = $rowDiag
                })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'uv'
                Status     = 'Atlandi'
                Action     = 'uv bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 6. Scoop
    if (& $shouldRunTool @('scoop')) {
        $scoopCmd = Get-Command scoop.cmd, scoop.exe, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($scoopCmd) {
            if (-not $Silent) { Write-Host "  [6/10] scoop paketleri taraniyor..." -ForegroundColor Cyan }
            $scoopExe = $scoopCmd.Source
            if ($isSimulation) {
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'scoop'
                    Status     = 'Guncel'
                    Action     = 'scoop status'
                    Diagnostic = 'Basarili'
                })
            } else {
                $isScoopPs1 = [string]::Equals([System.IO.Path]::GetExtension($scoopExe), '.ps1', [StringComparison]::OrdinalIgnoreCase)
                if ($isScoopPs1) {
                    $psHost = (Get-Process -Id $PID).Path
                    if (-not $psHost -or [System.IO.Path]::GetFileName($psHost) -notin @('pwsh.exe', 'powershell.exe')) {
                        $psHost = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
                    }
                    $procRes = Invoke-ArsenikCliProcess -FilePath $psHost -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $scoopExe, 'update', '*') -TimeoutSeconds 180
                } else {
                    $procRes = Invoke-ArsenikCliProcess -FilePath $scoopExe -ArgumentList @('update', '*') -TimeoutSeconds 180
                }
                $isOk = ($procRes.ExitCode -eq 0)
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'scoop'
                    Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                    Action     = 'scoop update *'
                    Diagnostic = $procRes.Diagnostic
                })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'scoop'
                Status     = 'Atlandi'
                Action     = 'scoop bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 7. Chocolatey
    if (& $shouldRunTool @('choco', 'chocolatey')) {
        $chocoCmd = Get-Command choco.exe, choco -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($chocoCmd) {
            if (-not $Silent) { Write-Host "  [7/10] chocolatey paketleri taraniyor..." -ForegroundColor Cyan }
            $chocoExe = $chocoCmd.Source
            if ($isSimulation) {
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'chocolatey'
                    Status     = 'Guncel'
                    Action     = 'choco outdated'
                    Diagnostic = 'Basarili'
                })
            } else {
                $procRes = Invoke-ArsenikCliProcess -FilePath $chocoExe -ArgumentList @('upgrade', 'all', '-y') -TimeoutSeconds 180
                $isOk = ($procRes.ExitCode -eq 0)
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'chocolatey'
                    Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                    Action     = 'choco upgrade all -y'
                    Diagnostic = $procRes.Diagnostic
                })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'chocolatey'
                Status     = 'Atlandi'
                Action     = 'choco bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 8. GitHub CLI (gh extensions)
    if (& $shouldRunTool @('gh')) {
        $ghCmd = Get-Command gh.exe, gh -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ghCmd) {
            if (-not $Silent) { Write-Host "  [8/10] GitHub CLI (gh) eklentileri taraniyor..." -ForegroundColor Cyan }
            $ghExe = $ghCmd.Source
            if ($isSimulation) {
                $scanProc = Invoke-ArsenikCliProcess -FilePath $ghExe -ArgumentList @('extension', 'list') -TimeoutSeconds 3
                if (-not $Silent) { Write-Host ("     -> gh: " + $(if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'eklenti taramasi tamamlandi.' })) -ForegroundColor $(if ($scanProc.TimedOut) { 'Yellow' } else { 'Green' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'gh'
                    Status     = if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'Guncel' }
                    Action     = 'gh extension list'
                    Diagnostic = if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'Basarili' }
                })
            } else {
                $procRes = Invoke-ArsenikCliProcess -FilePath $ghExe -ArgumentList @('extension', 'upgrade', '--all') -TimeoutSeconds 180
                $isOk = ($procRes.ExitCode -eq 0)
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'gh'
                    Status     = if ($isOk) { 'Basarili' } else { 'Basarisiz' }
                    Action     = 'gh extension upgrade --all'
                    Diagnostic = $procRes.Diagnostic
                })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'gh'
                Status     = 'Atlandi'
                Action     = 'gh bulunamadi'
                Diagnostic = 'Tool Not In PATH'
            })
        }
    }

    # 9. PNPM (Global)
    if (& $shouldRunTool @('pnpm', 'pnpm (-g)')) {
        $pnpmCmd = Get-Command pnpm.cmd, pnpm.exe, pnpm -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($pnpmCmd) {
            if (-not $Silent) { Write-Host "  [9/10] pnpm (-g) paketleri taraniyor..." -ForegroundColor Cyan }
            $pnpmExe = $pnpmCmd.Source
            if ($isSimulation) {
                $cliResults.Add([PSCustomObject]@{ Tool = 'pnpm (-g)'; Status = 'Guncel'; Action = 'pnpm list -g --depth=0'; Diagnostic = 'Basarili' })
            } else {
                $lsProc = Invoke-ArsenikCliProcess -FilePath $pnpmExe -ArgumentList @('ls', '-g', '--depth=0') -TimeoutSeconds 10
                $cleanPnpmLs = Remove-ArsenikAnsiAndSpinner -Text $lsProc.CombinedLog
                if ($lsProc.ExitCode -eq 0 -and ([string]::IsNullOrWhiteSpace($cleanPnpmLs) -or $cleanPnpmLs -match '(?i)No global packages found')) {
                    if (-not $Silent) { Write-Host "     -> [OK] pnpm: 0 global paket (guncel)." -ForegroundColor Green }
                    $cliResults.Add([PSCustomObject]@{ Tool = 'pnpm (-g)'; Status = 'Guncel'; Action = 'pnpm ls -g (0 paket)'; Diagnostic = 'Basarili (0 global paket)' })
                } else {
                    $procRes = Invoke-ArsenikCliProcess -FilePath $pnpmExe -ArgumentList @('update', '-g') -TimeoutSeconds 180
                    $isOk = ($procRes.ExitCode -eq 0)
                    $cliResults.Add([PSCustomObject]@{ Tool = 'pnpm (-g)'; Status = if ($isOk) { 'Basarili' } else { 'Basarisiz' }; Action = 'pnpm update -g'; Diagnostic = $procRes.Diagnostic })
                }
            }
        } else {
            $cliResults.Add([PSCustomObject]@{ Tool = 'pnpm (-g)'; Status = 'Atlandi'; Action = 'pnpm bulunamadi'; Diagnostic = 'Tool Not In PATH' })
        }
    }

    # 10. Bun
    if (& $shouldRunTool @('bun')) {
        $bunCmd = Get-Command bun.exe, bun -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($bunCmd) {
            if (-not $Silent) { Write-Host "  [10/10] bun denetleniyor..." -ForegroundColor Cyan }
            $bunExe = $bunCmd.Source
            if ($isSimulation) {
                $cliResults.Add([PSCustomObject]@{ Tool = 'bun'; Status = 'Guncel'; Action = 'bun --version'; Diagnostic = 'Basarili' })
            } else {
                $procRes = Invoke-ArsenikCliProcess -FilePath $bunExe -ArgumentList @('upgrade') -TimeoutSeconds 120
                $isOk = ($procRes.ExitCode -eq 0)
                $cliResults.Add([PSCustomObject]@{ Tool = 'bun'; Status = if ($isOk) { 'Basarili' } else { 'Basarisiz' }; Action = 'bun upgrade'; Diagnostic = $procRes.Diagnostic })
            }
        } else {
            $cliResults.Add([PSCustomObject]@{ Tool = 'bun'; Status = 'Atlandi'; Action = 'bun bulunamadi'; Diagnostic = 'Tool Not In PATH' })
        }
    }

    # 11. Optional PowerShell Modules (-IncludeModules; zero-network in DryRun)
    if ($IncludeModules -and (& $shouldRunTool @('modules', 'psmodules', 'powershell modules'))) {
        if ($isSimulation) {
            $modNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($mp in (($env:PSModulePath -split ';') | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
                if ([System.IO.Directory]::Exists($mp)) {
                    try {
                        foreach ($dir in [System.IO.Directory]::EnumerateDirectories($mp)) {
                            $null = $modNames.Add([System.IO.Path]::GetFileName($dir))
                        }
                    } catch { $null = $_ }
                }
            }
            $localModCount = $modNames.Count
            $cliResults.Add([PSCustomObject]@{
                Tool       = 'psmodules'
                Status     = 'Guncel'
                Action     = "Get-Module ($localModCount yerel modul)"
                Diagnostic = 'Basarili (DryRun ag taramasi kapali)'
            })
        } else {
            try {
                if (Get-Command Update-PSResource -ErrorAction SilentlyContinue) {
                    Update-PSResource -TrustRepository -ErrorAction Stop
                    $cliResults.Add([PSCustomObject]@{ Tool = 'psmodules'; Status = 'Basarili'; Action = 'Update-PSResource'; Diagnostic = 'Basarili' })
                } elseif (Get-Command Update-Module -ErrorAction SilentlyContinue) {
                    Update-Module -ErrorAction Stop
                    $cliResults.Add([PSCustomObject]@{ Tool = 'psmodules'; Status = 'Basarili'; Action = 'Update-Module'; Diagnostic = 'Basarili' })
                } else {
                    $cliResults.Add([PSCustomObject]@{ Tool = 'psmodules'; Status = 'Atlandi'; Action = 'PSResourceGet/PowerShellGet yok'; Diagnostic = 'Tool Not Found' })
                }
            } catch {
                $cliResults.Add([PSCustomObject]@{ Tool = 'psmodules'; Status = 'Basarisiz'; Action = 'PS Module Update'; Diagnostic = $_.Exception.Message })
            }
        }
    }

    # Standalone CLI Report (Arsenik Night TrueColor)
    if (-not $Silent) {
        Write-ArsenikBanner -Title 'CLI ARACLARI GUNCELLEME VE TESHIS RAPORU' -Accent 'Purple' -Width 78
        foreach ($r in $cliResults) {
            $lvl = switch -Wildcard ($r.Status) {
                'Basarili'       { 'OK' }
                'Guncel'         { 'OK' }
                'Atlandi'        { 'Skip' }
                '*Guncelleme*'   { 'Warn' }
                'Kismi*'         { 'Warn' }
                'Tarama Siniri*' { 'Warn' }
                'Kilitli*'       { 'Warn' }
                default          { 'Err' }
            }
            $badge = Format-ArsenikBadge -Text $r.Status -Level $lvl
            Write-Host ("   {0} {1,-14} | {2,-32} | {3}" -f $badge, $r.Tool, (Format-ArsenikTruncate -Text $r.Action -MaxLength 32), $r.Diagnostic)
        }
        Write-Host ''
    }

    return $cliResults
}

function global:cli-guncelle {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [switch]$DryRun,
        [switch]$Silent,
        [switch]$Force,
        [switch]$IncludePipPackages,
        [switch]$IncludeModules,
        [string[]]$Tool = @(),
        [string[]]$Exclude = @()
    )
    if ($PSBoundParameters.ContainsKey('WhatIf') -or $DryRun -or $WhatIfPreference -or $PSCmdlet.ShouldProcess('CLI Araclari', 'cli-guncelle')) {
        cliguncelle @PSBoundParameters
    }
}

function global:sistem-saglik {
    <#
    .SYNOPSIS
        Salt-okunur Windows 10/11 sistem, guvenlik, disk ve donanim uyumluluk saglik panosu.
    #>
    [CmdletBinding()]
    param(
        [switch]$Deep,
        [switch]$Json
    )

    if (-not $Json -and -not $global:ArsenikUiLoaded) {
        $uiPath = Join-Path $PSScriptRoot 'ui.ps1'
        if (Test-Path -LiteralPath $uiPath) { . $uiPath }
    }

    $cv = $null
    try { $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue } catch { $null = $_ }
    $buildStr = if ($cv) { "$($cv.CurrentBuildNumber).$($cv.UBR)" } else { [string][Environment]::OSVersion.Version.Build }
    $dispVer = if ($cv -and $cv.DisplayVersion) { [string]$cv.DisplayVersion } else { '-' }
    $pendingReboot = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
                     (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')

    $firmwareType = if ($env:firmware_type) { [string]$env:firmware_type } else { 'Bilinmiyor' }
    $bootPartStyle = 'Bilinmiyor'
    try {
        $bootDisk = Get-Disk -ErrorAction SilentlyContinue | Where-Object { $_.IsBoot -eq $true } | Select-Object -First 1
        if ($bootDisk -and $bootDisk.PartitionStyle) { $bootPartStyle = [string]$bootDisk.PartitionStyle }
    } catch { $null = $_ }

    $secureBoot = 'N/A'
    try { $secureBoot = [string](Confirm-SecureBootUEFI) } catch { $secureBoot = 'N/A' }
    $tpmText = 'N/A'
    try {
        $tpm = Get-Tpm -ErrorAction SilentlyContinue
        if ($tpm) { $tpmText = "Present=$($tpm.TpmPresent) Ready=$($tpm.TpmReady)" }
    } catch { $null = $_ }
    $vtx = 'N/A'
    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpu) { $vtx = [string]$cpu.VirtualizationFirmwareEnabled }
    } catch { $null = $_ }

    $wslInstalled = $false
    try {
        $wslSvc = Get-Service -Name 'WSLService', 'LxssManager' -ErrorAction SilentlyContinue
        $wslReg = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Lxss'
        $wslInstalled = ($null -ne $wslSvc) -or $wslReg
    } catch { $null = $_ }
    $wslVtxMismatch = ($vtx -eq 'False' -and $wslInstalled)

    $brokenWmicTasks = @()
    try {
        $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' })
        foreach ($tk in $tasks) {
            foreach ($act in @($tk.Actions)) {
                $exec = if ($act.Execute) { [string]$act.Execute } else { '' }
                $arg = if ($act.Arguments) { [string]$act.Arguments } else { '' }
                if ($exec -match '(?i)(^|\\)wmic(\.exe)?$|CheckStatus\.bat$' -or $arg -match '(?i)CheckStatus\.bat') {
                    $brokenWmicTasks += ($tk.TaskPath + $tk.TaskName)
                    break
                }
            }
        }
    } catch { $null = $_ }

    $badPnp = @()
    try { $badPnp = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'OK' -and $_.Status -ne 'Unknown' }) } catch { $null = $_ }
    $stoppedAuto = @()
    try { $stoppedAuto = @(Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' -and $_.DelayedAutoStart -ne $true }) } catch { $null = $_ }

    $trimText = 'Bilinmiyor'
    try {
        $fs = (fsutil behavior query DisableDeleteNotify 2>$null | Select-Object -First 1)
        if ($fs) { $trimText = $fs.Trim() }
    } catch { $null = $_ }

    $sysDrive = Get-PSDrive -Name C -ErrorAction SilentlyContinue
    $freeGb = if ($sysDrive) { [math]::Round($sysDrive.Free / 1GB, 1) } else { 0.0 }
    $tempMb = 0.0
    try {
        $tSum = (Get-ChildItem -LiteralPath $env:TEMP -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
        if ($tSum) { $tempMb = [math]::Round($tSum / 1MB, 1) }
    } catch { $null = $_ }

    $deepChecks = $null
    if ($Deep) {
        $dism = (dism /online /cleanup-image /checkhealth 2>&1 | Select-String -Pattern 'corruption|bozulma|successfully|basariyla' | Select-Object -First 1)
        $wmi = (winmgmt /verifyrepository 2>&1 | Select-Object -First 1)
        $deepChecks = [ordered]@{
            DismCheckHealth = if ($dism) { $dism.ToString().Trim() } else { 'Tamamlandi' }
            WmiRepository   = if ($wmi) { $wmi.ToString().Trim() } else { 'Tamamlandi' }
        }
    }

    if ($Json) {
        $reportObj = [ordered]@{
            DisplayVersion          = $dispVer
            Build                   = $buildStr
            PendingReboot           = [bool]$pendingReboot
            FirmwareType            = $firmwareType
            BootPartitionStyle      = $bootPartStyle
            SecureBoot              = $secureBoot
            Tpm                     = $tpmText
            VirtualizationEnabled   = $vtx
            WslVtxMismatch          = [bool]$wslVtxMismatch
            FreeDiskGB              = $freeGb
            TempMB                  = $tempMb
            TrimStatus              = $trimText
            ProblemPnpCount         = $badPnp.Count
            StoppedAutoServiceCount = $stoppedAuto.Count
            BrokenWmicTaskCount     = $brokenWmicTasks.Count
            DeepChecks              = $deepChecks
        }
        return ($reportObj | ConvertTo-Json -Depth 4)
    }

    Write-ArsenikBanner -Title 'SISTEM SAGLIK | Uyumluluk & Donanim Denetimi' -Subtitle ("Surum {0} | Derleme {1}" -f $dispVer, $buildStr) -Accent 'Cyan'
    Write-ArsenikSection -Title 'PLATFORM & GUVENLIK' -Accent 'Blue'
    Write-ArsenikKV -Key 'Bekleyen Yeniden Baslat' -Value $(if ($pendingReboot) { 'EVET' } else { 'Hayir' }) -ValueColor $(if ($pendingReboot) { 'Amber' } else { 'Green' })
    Write-ArsenikKV -Key 'Firmware / Disk Stili'   -Value ("{0} / {1}" -f $firmwareType, $bootPartStyle) -ValueColor $(if ($firmwareType -eq 'UEFI' -and $bootPartStyle -eq 'GPT') { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Secure Boot'             -Value $secureBoot -ValueColor $(if ($secureBoot -eq 'True') { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'TPM 2.0'                 -Value $tpmText -ValueColor $(if ($tpmText -like '*Ready=True*') { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'CPU Sanallastirma (VT)'  -Value $vtx -ValueColor $(if ($vtx -eq 'True') { 'Green' } else { 'Amber' })
    if ($wslVtxMismatch) {
        Write-ArsenikKV -Key 'WSL / VT-x Uyarisi'  -Value "BIOS'ta Intel VT-x/AMD-V kapali (UEFI girisi: shutdown /r /fw /t 0)" -ValueColor 'Amber'
    }
    Write-ArsenikSectionEnd

    Write-ArsenikSection -Title 'DISK, SURUCU & SERVISLER' -Accent 'Purple'
    Write-ArsenikKV -Key 'C: Bos Alan'             -Value ("{0} GB" -f $freeGb) -ValueColor $(if ($freeGb -ge 30) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Kullanici TEMP Boyutu'   -Value ("{0} MB" -f $tempMb) -ValueColor $(if ($tempMb -lt 1024) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'SSD TRIM'                -Value $trimText -ValueColor $(if ($trimText -match '=\s*0') { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Sorunlu PnP Aygiti'      -Value ([string]$badPnp.Count) -ValueColor $(if ($badPnp.Count -eq 0) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Durmus Otomatik Servis'  -Value ([string]$stoppedAuto.Count) -ValueColor $(if ($stoppedAuto.Count -eq 0) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Kirik wmic Gorevi'       -Value ([string]$brokenWmicTasks.Count) -ValueColor $(if ($brokenWmicTasks.Count -eq 0) { 'Green' } else { 'Amber' })
    Write-ArsenikSectionEnd

    if ($Deep -and $null -ne $deepChecks) {
        Write-ArsenikSection -Title 'DERIN KONTROL (-Deep)' -Accent 'Cyan'
        Write-ArsenikKV -Key 'DISM CheckHealth' -Value $deepChecks.DismCheckHealth -ValueColor 'Cyan'
        Write-ArsenikKV -Key 'WMI Deposu'       -Value $deepChecks.WmiRepository -ValueColor 'Cyan'
        Write-ArsenikSectionEnd
    }
    Write-Host ''
}

# --- END ARSENIK-CLI SYNC: SYSTEM ---
#endregion

#region [5] Network, Ping & Speed Tools
# ==============================================================================
#  [5] NETWORK, PING & SPEED TOOLS
#  Hiz testleri (hiz-capraz, waveform, tracerate, speedtest), DNS ve sizinti testleri, oyun pingi, port araclari, DNS onbellegi, IP adresleri, video indirme.
# ==============================================================================

# ==============================================================================
# ==============================================================================
#  HIZ-CAPRAZ: 3 Motorlu Çapraz Doğrulama Ağ ve Hız Testi
#  1. Ookla Speedtest CLI: Yerel ISS ara bağlantı kapasitesi ve ham hız
#  2. Cloudflare (speed.cloudflare.com): Bufferbloat, çok boyutlu paket davranışı ve yük altı gecikme
#  3. Fast.com (Netflix CDN): Netflix Open Connect CDN ile ISS video throttling (kısıtlama) tespiti
# ==============================================================================
function global:Test-BinaryTrust {
    [OutputType([bool])]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$ExpectedPublisher = ''
    )
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $false }

        # 1. Reparse Point / Symbolic Link cozumleme
        $resolvedPath = $Path
        try {
            $item = Get-Item -LiteralPath $Path -ErrorAction Stop
            if ($item.LinkType -and $item.Target) {
                $target = $item.Target
                if ($target -is [array]) { $target = $target[0] }
                if (Test-Path -LiteralPath $target) {
                    $resolvedPath = [System.IO.Path]::GetFullPath($target)
                }
            } elseif ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                if ([System.Environment]::Version.Major -ge 6) {
                    $linkTarget = [System.IO.File]::ResolveLinkTarget($Path, $true)
                    if ($linkTarget -and (Test-Path -LiteralPath $linkTarget.FullName)) {
                        $resolvedPath = $linkTarget.FullName
                    }
                }
            }
        } catch { Write-Verbose ("Symlink hedefi cozumlenemedi: " + $_.Exception.Message) }

        if (-not (Test-Path -LiteralPath $resolvedPath)) { return $false }

        # 2. Authenticode Dijital Imza Denetimi
        $sig = $null
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $resolvedPath -ErrorAction SilentlyContinue
        } catch { Write-Verbose ("Authenticode imza denetimi basarisiz: " + $_.Exception.Message) }

        if ($sig -and $sig.Status -eq 'Valid') {
            if ($ExpectedPublisher) {
                $subject = if ($sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
                if ($subject -like $ExpectedPublisher) {
                    return $true
                } else {
                    Write-Host "  [IMZA] Imza gecerli ama yayinci beklenenden farkli: $(Split-Path $resolvedPath -Leaf) -> $subject" -ForegroundColor Yellow
                    return $false
                }
            }
            return $true
        }

        # 3. Bilinen Resmi Imzasiz CLI Araclari Icin Guvenli Dogrulama
        $leaf = Split-Path $resolvedPath -Leaf
        if ($leaf -ieq 'speedtest.exe') {
            # Eger symlink ise hedefini cozumle
            $targetPath = $resolvedPath
            try {
                $item = Get-Item -LiteralPath $resolvedPath -ErrorAction SilentlyContinue
                if ($item -and $item.Target) { $targetPath = [string]$item.Target }
            } catch { Write-Verbose ("speedtest.exe hedef yolu okunamadi: " + $_.Exception.Message) }

            $trustedHashes = @(
                'C73C4AC2A7CDC48829FE0F9D7EC91CA41C8B434490D4EB3205AAD69C7AA3B921', # v1.2.0.84 x64
                '2EAEAE1C0DDC5E5830E53F9FDB5437B1B1E383921E90E2D122F0EC2555EC2945', # v1.1.1 x64
                'CF2886E2024ED53C8D40BF6BF167576DA6CA2DCB2C793A602B73489BF3F7EF81'  # v1.0.0 x64
            )
            # WinGet Packages veya WinGet Links altindaki resmi Ookla kurulumu
            $wingetPkgRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\Ookla.Speedtest.CLI_'
            $wingetLink = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\speedtest.exe'
            $isWingetOokla = [System.IO.Path]::GetFullPath($targetPath).StartsWith($wingetPkgRoot, [StringComparison]::OrdinalIgnoreCase) -or
                             [System.IO.Path]::GetFullPath($resolvedPath).StartsWith($wingetPkgRoot, [StringComparison]::OrdinalIgnoreCase) -or
                             [System.IO.Path]::GetFullPath($resolvedPath).Equals($wingetLink, [StringComparison]::OrdinalIgnoreCase)

            $currentHash = ''
            try {
                $currentHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant()
            } catch {
                try { $currentHash = (Get-FileHash -LiteralPath $resolvedPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant() } catch { Write-Verbose ("Ikincil SHA256 ozet hesaplamasi basarisiz: " + $_.Exception.Message) }
            }

            if ($isWingetOokla -or ($currentHash -and ($trustedHashes -contains $currentHash))) {
                return $true
            }
        }

        $statusText = if ($sig) { $sig.Status } else { 'yok' }
        Write-Host "  [IMZA] Gecersiz/eksik Authenticode imzasi: $(Split-Path $Path -Leaf) (Durum: $statusText)" -ForegroundColor Yellow
        return $false
    }
    catch {
        Write-Host "  [IMZA] Imza dogrulanamadi ($(Split-Path $Path -Leaf)): $($_.Exception.Message)" -ForegroundColor Yellow
        return $false
    }
}

function global:Get-KaanProfileDefaultGateway {
    <#
    .SYNOPSIS
        Etkin IPv4 ag gecitlerini dondurur (ayni adres bir kez).
    .DESCRIPTION
        Get-NetRoute bir CIM sorgusudur (~0,5 s ve NetTCPIP modulu); .NET'in arayuz listesi ayni
        bilgiyi modul yuklemeden, milisaniyeler icinde verir. Yalniz calisan, geri dongu ve tunel
        olmayan arayuzler ile 0.0.0.0 olmayan gecitler sayilir.
    #>
    [CmdletBinding()]
    param()
    $seen = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.OperationalStatus -ne [System.Net.NetworkInformation.OperationalStatus]::Up) { continue }
        if ($nic.NetworkInterfaceType -in @([System.Net.NetworkInformation.NetworkInterfaceType]::Loopback, [System.Net.NetworkInformation.NetworkInterfaceType]::Tunnel)) { continue }
        foreach ($gateway in $nic.GetIPProperties().GatewayAddresses) {
            $address = $gateway.Address
            if ($address.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork -or $address.Equals([System.Net.IPAddress]::Any)) { continue }
            if ($seen.Add($address.ToString())) { $address.ToString() }
        }
    }
}

function global:Measure-KaanProfileLatency {
    <#
    .SYNOPSIS
        Hedeflere paralel ICMP yankisi gonderir; gecikme, jitter ve kaybi olcer.
    .DESCRIPTION
        Her turda tum hedeflere ayni anda birer yanki gider (her hedefin kendi Ping nesnesi) ve tur,
        en yavas yanit ya da zaman asimi kadar surer: sure hedef sayisiyla degil tur sayisiyla buyur.
        Jitter, ayni hedefin ardisik yanitlari arasindaki farklarin ortalamasidir (RFC 3550'deki
        anlamiyla); farkli sunucularin pingleri arasindaki fark degildir. Yanit gelmeyen hedefte Min,
        Ortalama, Maks ve Jitter bos kalir, Kayip %100 olur.
    .PARAMETER Target
        Name ve Address alanli nesneler (hashtable da olur).
    .PARAMETER Count
        Hedef basina yanki sayisi.
    .PARAMETER TimeoutMs
        Tek yankinin zaman asimi.
    .PARAMETER IntervalMs
        Turlar arasindaki bekleme.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][object[]]$Target,
        [ValidateRange(1, 100)][int]$Count = 10,
        [ValidateRange(100, 10000)][int]$TimeoutMs = 1000,
        [ValidateRange(0, 5000)][int]$IntervalMs = 100
    )
    $targets = @($Target)
    $samples = @(foreach ($t in $targets) { , [System.Collections.Generic.List[double]]::new() })
    $pingers = @(foreach ($t in $targets) { [System.Net.NetworkInformation.Ping]::new() })
    try {
        # A target that has not answered the first three rounds is not asked again: one host that
        # drops ICMP would otherwise hold every round for the full timeout (~11 s for 10 rounds)
        $silent = @(foreach ($t in $targets) { $false })
        for ($round = 0; $round -lt $Count; $round++) {
            $tasks = @(for ($i = 0; $i -lt $targets.Count; $i++) {
                if ($silent[$i]) { $null; continue }
                try { $pingers[$i].SendPingAsync([string]$targets[$i].Address, $TimeoutMs) }
                catch {
                    # Still busy with a request that outlived the wait: a fresh Ping, this echo lost
                    $pingers[$i].Dispose()
                    $pingers[$i] = [System.Net.NetworkInformation.Ping]::new()
                    $null
                }
            })
            $pending = @($tasks | Where-Object { $null -ne $_ })
            if ($pending.Count) {
                try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$pending, $TimeoutMs + 2000) } catch { Write-Verbose ("Ping gorevleri beklenirken hata olustu: " + $_.Exception.Message) }
            }
            for ($i = 0; $i -lt $targets.Count; $i++) {
                $task = $tasks[$i]
                if ($null -ne $task -and $task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $task.Result.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                    $samples[$i].Add([double]$task.Result.RoundtripTime)
                }
                if ($round -eq 2 -and $samples[$i].Count -eq 0) { $silent[$i] = $true }
            }
            if ($IntervalMs -gt 0 -and $round -lt $Count - 1) { Start-Sleep -Milliseconds $IntervalMs }
        }
    } finally {
        foreach ($p in $pingers) { $p.Dispose() }
    }

    for ($i = 0; $i -lt $targets.Count; $i++) {
        $rtts = $samples[$i]
        $jitter = $null
        if ($rtts.Count -gt 1) {
            $diffs = for ($k = 1; $k -lt $rtts.Count; $k++) { [math]::Abs($rtts[$k] - $rtts[$k - 1]) }
            $jitter = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
        }
        [pscustomobject]@{
            Name    = [string]$targets[$i].Name
            Address = [string]$targets[$i].Address
            MinMs   = if ($rtts.Count) { ($rtts | Measure-Object -Minimum).Minimum } else { $null }
            AvgMs   = if ($rtts.Count) { [math]::Round(($rtts | Measure-Object -Average).Average, 1) } else { $null }
            MaxMs   = if ($rtts.Count) { ($rtts | Measure-Object -Maximum).Maximum } else { $null }
            JitterMs = $jitter
            LossPct = [math]::Round(100 * ($Count - $rtts.Count) / $Count, 0)
            Replies = $rtts.Count
        }
    }
}

function global:Get-KaanProfileBufferbloatGrade {
    <#
    .SYNOPSIS
        Yuk altindaki gecikme artisindan (ms) Waveform tarzi not: A+ <5, A <30, B <60, C <200, D <400, F.
    .DESCRIPTION
        Esikler Waveform'un yayimladigi tabloyla aynidir (8x8 Network Utility belgelerinde de ayni tablo).
        Onceki surum C ve D sinirlarini 100 / 200 ms aliyordu ve hatlari bir harf kotu notluyordu.
        Artis olculemediyse ($null) 'Olculemedi' doner.
    #>
    [CmdletBinding()]
    param([AllowNull()][object]$DeltaMs)
    if ($null -eq $DeltaMs) { return 'Olculemedi' }
    $d = [double]$DeltaMs
    if ($d -lt 5) { 'A+' } elseif ($d -lt 30) { 'A' } elseif ($d -lt 60) { 'B' } elseif ($d -lt 200) { 'C' } elseif ($d -lt 400) { 'D' } else { 'F' }
}

function global:Get-KaanProfilePercentile {
    <#
    .SYNOPSIS
        Siralanmis orneklerden dogrusal aradegerli yuzdelik (0..1); ornek yoksa $null.
    #>
    [CmdletBinding()]
    param([double[]]$Values, [ValidateRange(0.0, 1.0)][double]$Percentile)
    $sorted = @($Values | Sort-Object)
    if ($sorted.Count -eq 0) { return $null }
    $position = ($sorted.Count - 1) * $Percentile
    $low = [math]::Floor($position)
    $high = [math]::Ceiling($position)
    if ($low -eq $high) { return [double]$sorted[$low] }
    return [double]($sorted[$low] + ($sorted[$high] - $sorted[$low]) * ($position - $low))
}

function global:Invoke-KaanProfileCloudflareSpeed {
    <#
    .SYNOPSIS
        speed.cloudflare.com'u Cloudflare'in acik kaynak test motorunun yontemiyle olcer; istenirse yuk altinda gecikme (bufferbloat).
    .DESCRIPTION
        Yontem github.com/cloudflare/speedtest varsayilanlaridir:
          Gecikme  : bos isteklerde ilk bayta kadar gecen sure, sunucunun Server-Timing ile bildirdigi isleme
                     suresi dusulerek; medyan. Jitter ardisik farklarin ortalamasidir.
          Hiz      : istek boyutu kademeli buyur (indirme 100 KB..100 MB, yukleme 100 KB..50 MB). Istek basina
                     hiz govdenin ilk baytindan sonuna kadar olculur; 10 ms'den kisa istekler sayilmaz, sonuc
                     90. yuzdeliktir. Bir istek 1 sn'yi gecince o yon biter.
        Onceki olcum tek bir 20 MB istegin toplam suresiydi: TCP yavas baslangici ve gecikme de sureye girdigi
        icin hizli hatlarda sonuc gercegin cok altinda kaliyordu.
        -LoadedLatency: her yonde LoadSeconds boyunca 4 paralel akisla hat doyurulur ve ayri bir baglantidan
        gecikme sondalari gonderilir; artis = yukte medyan - bosta medyan. Yuk akislari tamamen .NET icinde
        akar; sonda yanitlari Task.WaitAny olay dongusunde geldikleri anda damgalanir.
    .PARAMETER LoadedLatency
        Yuk altinda gecikme (bufferbloat) olcumunu da yapar.
    .PARAMETER LoadSeconds
        Yuk altinda gecikme icin her yonun suresi.
    .PARAMETER MaxBytes
        Tek istegin en buyuk boyutu (varsayilan 100 MB).
    .PARAMETER SkipBandwidth
        Kademeli hiz olcumunu atlar; bos gecikme (ve -LoadedLatency ile yuk altinda gecikme) yine olculur.
    .PARAMETER Quiet
        Ara adim satirlarini yazmaz.
    #>
    [CmdletBinding()]
    param(
        [switch]$SkipDownload,
        [switch]$SkipUpload,
        [switch]$SkipBandwidth,
        [switch]$LoadedLatency,
        [ValidateRange(3, 30)][int]$LoadSeconds = 7,
        [ValidateRange(1000000, 99999999)][long]$MaxBytes = 99999999,
        [switch]$Quiet,
        # Testler icin yerel bir sunucu; varsayilan speed.cloudflare.com
        [string]$BaseUri = 'https://speed.cloudflare.com'
    )
    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { Write-Verbose ("System.Net.Http derlemesi yuklenemedi: " + $_.Exception.Message) }
    if (-not ('System.Net.Http.HttpClient' -as [type])) { throw "System.Net.Http.HttpClient bulunamadi." }

    $base = $BaseUri.TrimEnd('/')
    $say = { param([string]$Text) if (-not $Quiet) { Write-Host "  * $Text" -ForegroundColor Gray } }
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        # .NET Framework: ayni sunucuya varsayilan en fazla 2 baglanti (yuk akislarinin arkasinda sondalar
        # sirada bekler, sahte yuksek gecikme olculur) ve POST'ta Expect: 100-continue (her yuklemeye bir tur)
        $servicePoint = [System.Net.ServicePointManager]::FindServicePoint([uri]$base)
        if ($servicePoint.ConnectionLimit -lt 16) { $servicePoint.ConnectionLimit = 16 }
        $servicePoint.Expect100Continue = $false
    }
    $newClient = {
        $c = [System.Net.Http.HttpClient]::new()
        $c.Timeout = [TimeSpan]::FromSeconds(60)
        $c.DefaultRequestHeaders.ExpectContinue = $false
        $c.DefaultRequestHeaders.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) KaanProfile')
        $c
    }
    $headersRead = [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead
    $serverMs = {
        param($Response)
        $values = $null
        if ($Response.Headers.TryGetValues('Server-Timing', [ref]$values)) {
            # "cfSpeedEdge;dur=0, cfSpeedWorker;dur=0" ve sure tasimayan cfL4; en buyuk dur alinir
            $durations = @(foreach ($v in $values) { foreach ($m in [regex]::Matches([string]$v, 'dur=([0-9.]+)')) { [double]$m.Groups[1].Value } })
            if ($durations.Count) { return [double](($durations | Measure-Object -Maximum).Maximum) }
        }
        return 0.0
    }
    $metaHeader = {
        param($Response, [string]$Name)
        $values = $null
        if ($Response.Headers.TryGetValues($Name, [ref]$values)) { return [string]@($values)[0] }
        return $null
    }
    $median = { param($Values) Get-KaanProfilePercentile -Values @($Values) -Percentile 0.5 }
    $jitterOf = {
        param([double[]]$Values)
        if ($Values.Count -lt 2) { return $null }
        $diffs = for ($k = 1; $k -lt $Values.Count; $k++) { [math]::Abs($Values[$k] - $Values[$k - 1]) }
        [math]::Round(($diffs | Measure-Object -Average).Average, 1)
    }

    $client = & $newClient
    $probeClient = & $newClient
    $buffer = [byte[]]::new(262144)
    $payload = $null
    $result = [ordered]@{
        Status = 'Failed'; Engine = 'Cloudflare (speed.cloudflare.com, resmi motor yontemi)'; Colo = $null
        PingMs = $null; JitterMs = $null; DownloadMbps = $null; UploadMbps = $null
        LoadedDownloadPingMs = $null; LoadedUploadPingMs = $null; DownloadDeltaMs = $null; UploadDeltaMs = $null; Grade = $null
        RateLimited = $false
    }
    # Cloudflare cok sik testte HTTP 429 ile istek sinirlar (olculdu). Reddedilen istek sayilmaz, o asama durur:
    # eskiden reddedilen yuk akisi aninda yeniden aciliyor (istek firtinasi) ve akmayan "yuk" 0 ms artis, yani
    # sahte bir iyi not uretiyordu.
    $refused = {
        param($Response)
        $code = [int]$Response.StatusCode
        if ($code -eq 429) { $result.RateLimited = $true }
        Write-KaanProfileTrace -Scope "Speed" -Message "speed.cloudflare.com HTTP $code dondu."
    }
    try {
        # -- Gecikme: 1 isinma + 20 ornek (ayni baglanti; TLS el sikismasi olcume girmez)
        & $say 'Bos gecikme olculuyor (20 ornek, sunucu suresi dusulur)...'
        $latencies = [System.Collections.Generic.List[double]]::new()
        for ($i = 0; $i -lt 21 -and -not $result.RateLimited; $i++) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $resp = $client.GetAsync("$base/__down?bytes=0", $headersRead).GetAwaiter().GetResult()
                $elapsed = $sw.Elapsed.TotalMilliseconds
                try {
                    if (-not $resp.IsSuccessStatusCode) { & $refused $resp }
                    elseif ($i -eq 0) {
                        # Veri merkezi kodu (IST, FRA...). Ayni yanitta IP ve konum da gelir; onlar okunmaz.
                        $result.Colo = & $metaHeader $resp 'colo'
                        # -cmatch: Windows PowerShell 5.1'de -match kulture gore buyuk/kucuk harf esler; tr-TR'de
                        # 'IST' -match '[A-Z]' False doner ve kod kaybolurdu (Sonnet incelemesinde bulundu)
                        if (-not $result.Colo -and [string](& $metaHeader $resp 'CF-RAY') -cmatch '-([A-Z]{3})$') { $result.Colo = $Matches[1] }
                    }
                    else { $latencies.Add([math]::Max(0.0, $elapsed - (& $serverMs $resp))) }
                } finally { $resp.Dispose() }
            } catch { Write-KaanProfileTrace -Scope "Speed" -Message "Gecikme istegi: $($_.Exception.Message)" }
        }
        if ($result.RateLimited) { throw "speed.cloudflare.com istek sinirina takildi (HTTP 429); birkac dakika sonra tekrar deneyin." }
        if ($latencies.Count -eq 0) { throw "speed.cloudflare.com yanit vermedi." }
        $unloaded = & $median $latencies
        $result.PingMs = [math]::Round($unloaded, 1)
        $result.JitterMs = & $jitterOf $latencies.ToArray()

        # -- Bant genisligi: kademeli boyutlar, istek basina hiz, 90. yuzdelik
        $measureSets = {
            param([object[]]$Sets, [scriptblock]$Once)
            $mbps = [System.Collections.Generic.List[double]]::new()
            :sets foreach ($set in $Sets) {
                for ($n = 0; $n -lt $set[1]; $n++) {
                    $sample = $null
                    try { $sample = & $Once ([long]$set[0]) } catch { Write-KaanProfileTrace -Scope "Speed" -Message "Hiz istegi ($($set[0]) B): $($_.Exception.Message)" }
                    if ($result.RateLimited) { break sets }
                    if ($null -eq $sample) { continue }
                    if ($sample.DurationMs -ge 10) { $mbps.Add(($sample.Bytes * 8.0) / ($sample.DurationMs / 1000.0) / 1000000.0) }
                    if ($sample.DurationMs -ge 1000) { break sets }
                }
            }
            $p90 = Get-KaanProfilePercentile -Values $mbps.ToArray() -Percentile 0.9
            if ($null -eq $p90) { $null } else { [math]::Round($p90, 2) }
        }
        if (-not $SkipDownload -and -not $SkipBandwidth) {
            & $say 'Indirme hizi olculuyor (100 KB -> 100 MB kademeli istekler)...'
            $downloadOnce = {
                param([long]$Bytes)
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                $resp = $client.GetAsync("$base/__down?bytes=$Bytes", $headersRead).GetAwaiter().GetResult()
                try {
                    if (-not $resp.IsSuccessStatusCode) { & $refused $resp; return $null }
                    $bodyStart = $sw.Elapsed.TotalMilliseconds
                    $stream = $resp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                    $total = 0L
                    while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) { $total += $read }
                    [pscustomobject]@{ Bytes = $total; DurationMs = $sw.Elapsed.TotalMilliseconds - $bodyStart }
                } finally { $resp.Dispose() }
            }
            # Cloudflare 100 000 000 bayt ve ustunu 403 ile reddeder (olculdu); en buyuk istek 99 999 999 bayttir
            $downloadSets = @(@(100000, 10), @(1000000, 8), @(10000000, 6), @(25000000, 4), @(99999999, 3)) | Where-Object { $_[0] -le $MaxBytes }
            $result.DownloadMbps = & $measureSets $downloadSets $downloadOnce
        }
        if (-not $SkipUpload -and -not $SkipBandwidth -and -not $result.RateLimited) {
            & $say 'Yukleme hizi olculuyor (100 KB -> 50 MB kademeli istekler)...'
            $uploadMax = [math]::Min($MaxBytes, 50000000)
            $payload = [byte[]]::new($uploadMax)
            (New-Object System.Random).NextBytes($payload)
            $uploadOnce = {
                param([long]$Bytes)
                $content = [System.Net.Http.ByteArrayContent]::new($payload, 0, [int]$Bytes)
                try {
                    $sw = [System.Diagnostics.Stopwatch]::StartNew()
                    $resp = $client.PostAsync("$base/__up", $content).GetAwaiter().GetResult()
                    $elapsed = $sw.Elapsed.TotalMilliseconds
                    try {
                        if (-not $resp.IsSuccessStatusCode) { & $refused $resp; return $null }
                        # Sunucu suresi DUSULMEZ: __up'ta Server-Timing govdenin alinmasini da kapsar ve dusulunce
                        # aktarim suresi sifira yaklasip hiz binlerce Mbps cikiyordu (olculdu). Yalniz bos gecikme dusulur.
                        [pscustomobject]@{ Bytes = $Bytes; DurationMs = $elapsed - $unloaded }
                    } finally { $resp.Dispose() }
                } finally { $content.Dispose() }
            }
            $uploadSets = @(@(100000, 8), @(1000000, 6), @(10000000, 4), @(25000000, 4), @(50000000, 3)) | Where-Object { $_[0] -le $uploadMax }
            $result.UploadMbps = & $measureSets $uploadSets $uploadOnce
        }

        # Istek sinirina takildiysa yuk asamasi yapilmaz: reddedilecek istekler siniri yalniz uzatir
        if ($LoadedLatency -and -not $result.RateLimited) {
            # -- Yuk altinda gecikme: tek is parcacikli olay dongusu. Bekleyen her gorev (akis okumalari, yuklemeler,
            #    sonda) Task.WaitAny'ye verilir; biten gorev o anda damgalanir, okuma hemen yeniden kurulur.
            $runLoaded = {
                param([bool]$Upload)
                $streams = 4
                $cts = [System.Threading.CancellationTokenSource]::new()
                $loadClient = & $newClient
                $probes = [System.Collections.Generic.List[double]]::new()
                $roles = [System.Collections.Generic.List[object]]::new()
                $accepted = 0
                $rejected = 0
                $warmupMs = 1500.0
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                # Bir yuvayi (yeniden) baslatir; rol nesnesi yerinde guncellenir
                $startStream = {
                    param($Role)
                    $Role.Response = $null
                    $Role.Stream = $null
                    if ($Upload) {
                        $Role.Kind = 'post'
                        $Role.Content = [System.Net.Http.ByteArrayContent]::new($payload)
                        $Role.Task = $loadClient.PostAsync("$base/__up", $Role.Content, $cts.Token)
                    } else {
                        $Role.Kind = 'head'
                        $Role.Content = $null
                        $Role.Task = $loadClient.GetAsync("$base/__down?bytes=99999999", $headersRead, $cts.Token)
                    }
                }
                # Reddedilen yuva yeniden ACILMAZ: aninda yeniden istemek 429'u istek firtinasina ceviriyordu
                $retire = {
                    param($Role, $Response)
                    if ($Response) { & $refused $Response; $Response.Dispose() }
                    if ($Role.Content) { $Role.Content.Dispose(); $Role.Content = $null }
                    $Role.Kind = 'dead'
                    $Role.Task = $null
                }
                try {
                    for ($s = 0; $s -lt $streams; $s++) {
                        $role = [pscustomobject]@{ Kind = $null; Task = $null; Content = $null; Response = $null; Stream = $null }
                        & $startStream $role
                        $roles.Add($role)
                    }
                    $probe = $null
                    $nextProbeAt = $warmupMs
                    $endAt = $warmupMs + ($LoadSeconds * 1000.0)
                    while ($sw.Elapsed.TotalMilliseconds -lt $endAt) {
                        $live = @($roles | Where-Object { $_.Kind -ne 'dead' })
                        if ($live.Count -eq 0) { break }
                        $now = $sw.Elapsed.TotalMilliseconds
                        if ($null -eq $probe -and $now -ge $nextProbeAt) {
                            $probe = [pscustomobject]@{ Start = $now; Task = $probeClient.GetAsync("$base/__down?bytes=0", $headersRead) }
                        }
                        $waitTasks = [System.Collections.Generic.List[System.Threading.Tasks.Task]]::new()
                        foreach ($role in $live) { $waitTasks.Add($role.Task) }
                        if ($probe) { $waitTasks.Add($probe.Task) }
                        $timeout = [int][math]::Max(1, [math]::Min($endAt - $now, $(if ($probe) { 250 } else { $nextProbeAt - $now })))
                        $index = [System.Threading.Tasks.Task]::WaitAny($waitTasks.ToArray(), $timeout)
                        $now = $sw.Elapsed.TotalMilliseconds
                        if ($index -lt 0) { continue }
                        if ($probe -and $index -eq $live.Count) {
                            if ($probe.Task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) {
                                $resp = $probe.Task.Result
                                try {
                                    # Yalniz yukun gercekten aktigi bir anda alinan sonda sayilir
                                    if ($resp.IsSuccessStatusCode -and ($Upload -or $accepted -gt 0)) { $probes.Add([math]::Max(0.0, $now - $probe.Start - (& $serverMs $resp))) }
                                } finally { $resp.Dispose() }
                            }
                            $probe = $null
                            $nextProbeAt = $now + 100
                            continue
                        }
                        $role = $live[$index]
                        $ok = $role.Task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion
                        switch ($role.Kind) {
                            'head' {
                                if ($ok -and $role.Task.Result.IsSuccessStatusCode) {
                                    # Govde .NET icinde Stream.Null'a akar: okumalar PowerShell dongusunden gecseydi
                                    # hizli hatlarda dongu darbogaz olur, hat doymaz ve sonda damgalari gecikirdi
                                    $accepted++
                                    $role.Response = $role.Task.Result
                                    $role.Stream = $role.Response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                                    $role.Kind = 'read'
                                    $role.Task = $role.Stream.CopyToAsync([System.IO.Stream]::Null, 262144, $cts.Token)
                                } else {
                                    $rejected++
                                    & $retire $role $(if ($ok) { $role.Task.Result })
                                }
                            }
                            'read' {
                                $role.Response.Dispose()
                                & $startStream $role
                            }
                            'post' {
                                if ($ok -and $role.Task.Result.IsSuccessStatusCode) {
                                    $accepted++
                                    $role.Task.Result.Dispose()
                                    $role.Content.Dispose()
                                    & $startStream $role
                                } else {
                                    $rejected++
                                    & $retire $role $(if ($ok) { $role.Task.Result })
                                }
                            }
                        }
                    }
                } finally {
                    # Iptal, sonra yanitlari kapat (bekleyen okumalari o bitirir), sonra hepsini tek seferde bekle
                    $cts.Cancel()
                    foreach ($role in $roles) { if ($role.Response) { $role.Response.Dispose() } }
                    $pending = @($roles | Where-Object { $null -ne $_.Task } | ForEach-Object { $_.Task }) + @(if ($probe) { $probe.Task })
                    if ($pending.Count) { try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$pending, 3000) } catch { Write-Verbose ("Bekleyen HTTP gorevleri kapatilirken hata olustu: " + $_.Exception.Message) } }
                    foreach ($role in $roles) {
                        if ($role.Task -and $role.Kind -ne 'read' -and $role.Task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $role.Task.Result -is [System.IDisposable]) { $role.Task.Result.Dispose() }
                        if ($role.Content) { $role.Content.Dispose() }
                    }
                    if ($probe -and $probe.Task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) { $probe.Task.Result.Dispose() }
                    $loadClient.Dispose()
                    $cts.Dispose()
                }
                # Bir yukleme istegi suresi icinde bitmeyebilir: reddedilmeden akan her yukleme de kabul sayilir
                if ($Upload) { $accepted += @($roles | Where-Object { $_.Kind -eq 'post' }).Count }
                Write-KaanProfileTrace -Scope "Speed" -Message ("Yuk ({0}): {1} sonda, {2} kabul / {3} ret ({4} sn, {5} akis)." -f $(if ($Upload) { 'yukleme' } else { 'indirme' }), $probes.Count, $accepted, $rejected, $LoadSeconds, $streams)
                # Hic yuk kabul edilmediyse olcum yoktur: "0 ms artis" sahte bir iyi not olurdu
                [pscustomobject]@{
                    LoadedPingMs = if ($accepted -gt 0 -and $probes.Count) { [math]::Round((& $median $probes), 1) } else { $null }
                    Probes       = $probes.Count
                }
            }
            if (-not $SkipDownload) {
                & $say ("Indirme yukunde gecikme olculuyor ({0} sn, 4 paralel akis)..." -f $LoadSeconds)
                $down = & $runLoaded $false
                $result.LoadedDownloadPingMs = $down.LoadedPingMs
                if ($null -ne $down.LoadedPingMs) { $result.DownloadDeltaMs = [math]::Round([math]::Max(0.0, $down.LoadedPingMs - $unloaded), 1) }
            }
            # Indirme yukunde 429 geldiyse yukleme yuku de reddedilir; denemek siniri yalniz uzatir
            if (-not $SkipUpload -and -not $result.RateLimited) {
                & $say ("Yukleme yukunde gecikme olculuyor ({0} sn, 4 paralel akis)..." -f $LoadSeconds)
                if ($null -eq $payload) {
                    $payload = [byte[]]::new(25000000)
                    (New-Object System.Random).NextBytes($payload)
                }
                $up = & $runLoaded $true
                $result.LoadedUploadPingMs = $up.LoadedPingMs
                if ($null -ne $up.LoadedPingMs) { $result.UploadDeltaMs = [math]::Round([math]::Max(0.0, $up.LoadedPingMs - $unloaded), 1) }
            }
            $deltas = @($result.DownloadDeltaMs, $result.UploadDeltaMs | Where-Object { $null -ne $_ })
            $result.Grade = Get-KaanProfileBufferbloatGrade -DeltaMs $(if ($deltas.Count) { ($deltas | Measure-Object -Maximum).Maximum } else { $null })
        }
        $result.Status = 'Success'
    } finally {
        $client.Dispose()
        $probeClient.Dispose()
    }
    [pscustomobject]$result
}

function global:ConvertTo-KaanProfileWaveformResult {
    <#
    .SYNOPSIS
        Invoke-KaanProfileCloudflareSpeed sonucundan hiz-capraz / waveform'un bufferbloat sonuc nesnesi.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Speed)
    $grade = if ($Speed.Grade) { [string]$Speed.Grade } else { 'Olculemedi' }
    $gradeText = switch ($grade) {
        'A+' { "Mukemmel - Sifir Bufferbloat. Oyun, yayin ve konferans icin ideal." }
        'A'  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
        'B'  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
        'C'  { "Orta - Yuk altinda ping dalgalanmasi var. Oyun sirasinda indirme/yukleme yapilmamali." }
        'D'  { "Zayif - Yuksek tampon birikmesi. Hat doluyken takilmalar olusur." }
        'F'  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM (Cake/FQ-CoDel) onerilir." }
        default { "Yuk altinda gecikme sondasi donmedi; not verilemedi." }
    }
    # -f: diger satirlar gibi kulture gore (tr-TR'de 13,5); "+$v" araya InvariantCulture ile 13.5 yaziyordu
    $deltaText = { param($v) if ($null -eq $v) { 'olculemedi' } else { "+{0} ms" -f $v } }
    [pscustomobject]@{
        Status               = 'Success'
        Engine               = 'Waveform Bufferbloat Engine (speed.cloudflare.com)'
        Grade                = $grade
        GradeText            = $gradeText
        UnloadedPingMs       = $Speed.PingMs
        JitterMs             = $Speed.JitterMs
        LoadedDownloadPingMs = $Speed.LoadedDownloadPingMs
        LoadedUploadPingMs   = $Speed.LoadedUploadPingMs
        DownloadDeltaMs      = & $deltaText $Speed.DownloadDeltaMs
        UploadDeltaMs        = & $deltaText $Speed.UploadDeltaMs
        DownloadMbps         = $Speed.DownloadMbps
        UploadMbps           = $Speed.UploadMbps
    }
}

function global:Write-KaanProfileBufferbloatReport {
    <#
    .SYNOPSIS
        ConvertTo-KaanProfileWaveformResult nesnesini renkli yazar (-Detailed: hiz satirlari ve web tavsiyesi de).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)]$Result, [switch]$Detailed)
    $gradeColor = switch ($Result.Grade) {
        'A+' { 'Green' } 'A' { 'Green' } 'B' { 'Cyan' } 'C' { 'Yellow' } 'D' { 'DarkYellow' } 'F' { 'Red' } default { 'DarkGray' }
    }
    $loadedLine = {
        param($Loaded, $Delta)
        if ($null -eq $Loaded) { return @('olculemedi', 'DarkGray') }
        # Renk sayidan hesaplanir; metni ("+13,5 ms") geri ayristirmak tr-TR'de 135 verirdi
        $d = [math]::Max(0.0, [double]$Loaded - [double]$Result.UnloadedPingMs)
        $color = if ($d -lt 30) { 'Green' } elseif ($d -lt 60) { 'Yellow' } else { 'Red' }
        @(("{0} ms ({1})" -f $Loaded, $Delta), $color)
    }
    $down = & $loadedLine $Result.LoadedDownloadPingMs $Result.DownloadDeltaMs
    $up = & $loadedLine $Result.LoadedUploadPingMs $Result.UploadDeltaMs
    Write-Host ""
    Write-Host "  | Waveform Notu  : " -NoNewline -ForegroundColor Gray
    Write-Host ("[ {0} ] {1}" -f $Result.Grade, $Result.GradeText) -ForegroundColor $gradeColor
    Write-Host ("  | Temel Gecikme  : {0} ms (Jitter: +-{1} ms)" -f $Result.UnloadedPingMs, $Result.JitterMs) -ForegroundColor Gray
    Write-Host ("  | Indirmede      : {0}" -f $down[0]) -ForegroundColor $down[1]
    Write-Host ("  | Yuklemede      : {0}" -f $up[0]) -ForegroundColor $up[1]
    if ($Detailed) {
        foreach ($row in @(@('Indirme Hizi', $Result.DownloadMbps, 'Cyan'), @('Yukleme Hizi', $Result.UploadMbps, 'Magenta'))) {
            $text = if ($null -eq $row[1]) { 'olculemedi' } else { "{0} Mbps  [{1} MB/s]" -f $row[1], [math]::Round($row[1] / 8, 2) }
            Write-Host ("  | {0,-14} : {1}" -f $row[0], $text) -ForegroundColor $row[2]
        }
    }
    Write-Host "  | Web Raporu     : https://www.waveform.com/tools/bufferbloat (waveform -Web)" -ForegroundColor DarkGray
}

function global:hiz-capraz {
    <#
    .SYNOPSIS
        5 motorlu senkronize capraz dogrulama ag ve hiz testi.
    .DESCRIPTION
        -PingOnly (ya da -Latency) yalniz gecikme motorunu calistirir: ag gecidi, Cloudflare, Google,
        Quad9 ve oyun sunucularina paralel yankilarla min / ortalama / maks / jitter / kayip tablosu,
        birkac saniyede.
    #>
    [CmdletBinding()]
    param(
        [switch]$CrossValidate,
        [switch]$OoklaOnly,
        [switch]$CloudflareOnly,
        [switch]$FastOnly,
        [Alias('Latency')]
        [switch]$PingOnly,
        [switch]$WaveformOnly,
        [switch]$Web,
        [switch]$Json
    )

    if ($Web) {
        Write-Host "  * Waveform Bufferbloat resmi web araci aciliyor..." -ForegroundColor Cyan
        Start-Process "https://www.waveform.com/tools/bufferbloat"
        return
    }

    $runSpecific = $OoklaOnly -or $CloudflareOnly -or $FastOnly -or $PingOnly -or $WaveformOnly
    $runAll = (-not $runSpecific) -or $CrossValidate
    $runOokla      = $runAll -or $OoklaOnly
    $runCloudflare = $runAll -or $CloudflareOnly
    $runFast       = $runAll -or $FastOnly
    $runPing       = $runAll -or $PingOnly
    $runWaveform   = $runAll -or $WaveformOnly

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [CAPRAZ DOGRULAMA HIZ TESTI] 5 MOTORLU AG & BUFFERBLOAT ANALIZI" -ForegroundColor White
    Write-Host "   1. Ookla  |  2. Cloudflare  |  3. Fast.com  |  4. PingZero  |  5. Waveform" -ForegroundColor DarkCyan
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $ooklaResult    = $null
    $cfResult       = $null
    $fastResult     = $null
    $pingResult     = $null
    $waveformResult = $null

    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { Write-Verbose ("System.Net.Http derlemesi yuklenemedi: " + $_.Exception.Message) }
    $httpClient = $null
    if ('System.Net.Http.HttpClient' -as [type]) {
        $httpClient = [System.Net.Http.HttpClient]::new()
        $httpClient.Timeout = [TimeSpan]::FromSeconds(60)
        $httpClient.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
        $httpClient.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")
    }

    try {
        # ----------------------------------------------------------------------
        # 1. OOKLA SPEEDTEST
        # ----------------------------------------------------------------------
        if ($runOokla) {
            Write-Host "`n  [1/5] OOKLA SPEEDTEST (Yerel ISS Kapasitesi & Ham Hiz)" -ForegroundColor DarkCyan
            $speedtestCmd = Get-Command speedtest.exe -ErrorAction SilentlyContinue
            $speedtestExe = if ($speedtestCmd) { $speedtestCmd.Source } else { $null }
            if (-not $speedtestExe) {
                $candidates = @(
                    "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe",
                    "$env:ProgramFiles\Speedtest\speedtest.exe",
                    "$env:LOCALAPPDATA\Programs\speedtest\speedtest.exe"
                )
                foreach ($cand in $candidates) {
                    if (Test-Path -LiteralPath $cand) { $speedtestExe = $cand; break }
                }
            }

            $ooklaExecuted = $false
            if ($speedtestExe -and -not (Test-BinaryTrust -Path $speedtestExe -ExpectedPublisher "*Ookla*")) {
                Write-Host "  [HATA] Ookla Speedtest CLI imza dogrulamasini gecemedi: $speedtestExe" -ForegroundColor Red
                $speedtestExe = $null
            }
            if ($speedtestExe) {
                try {
                    Write-Host "  * Ookla Speedtest CLI baglantisi sinaniyor..." -ForegroundColor Gray
                    $global:LASTEXITCODE = 0
                    $rawOutput = & $speedtestExe --accept-license --accept-gdpr -f json -p no 2>&1
                    $parsed = $null
                    foreach ($line in @($rawOutput)) {
                        $lineStr = "$line".Trim()
                        if ($lineStr -match '"type"\s*:\s*"result"' -or ($lineStr -match '"download"' -and $lineStr -match '"bandwidth"')) {
                            try {
                                $candidate = $lineStr | ConvertFrom-Json -ErrorAction Stop
                                if ($candidate -and $candidate.download -and [double]$candidate.download.bandwidth -gt 0) {
                                    $parsed = $candidate
                                    break
                                }
                            } catch { Write-Verbose ("Ookla JSON satiri ayristirilamadi: " + $_.Exception.Message) }
                        }
                    }
                    if ($parsed -and -not $parsed.PSObject.Properties['error'] -and $parsed.download -and [double]$parsed.download.bandwidth -gt 0) {
                        $ooklaResult = [pscustomobject]@{
                            Status       = "Success"
                            Engine       = "Ookla Speedtest CLI"
                            Server       = "$($parsed.server.name) - $($parsed.server.location)"
                            ISP          = $parsed.isp
                            PingMs       = [math]::Round([double]$parsed.ping.latency, 1)
                            JitterMs     = [math]::Round([double]$parsed.ping.jitter, 1)
                            DownloadMbps = [math]::Round(([double]$parsed.download.bandwidth * 8) / 1000000, 2)
                            UploadMbps   = [math]::Round(([double]$parsed.upload.bandwidth * 8) / 1000000, 2)
                        }
                        $ooklaExecuted = $true
                    } else {
                        Write-Host "  [!] Ookla CLI cikti vermedi; HTTP motoruna geciliyor..." -ForegroundColor Cyan
                    }
                } catch {
                    Write-Host "  [!] Ookla CLI calisma hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }

            if (-not $ooklaExecuted -and $httpClient) {
                try {
                    Write-Host "  * Ookla altyapi sunucu listesi aliniyor..." -ForegroundColor Gray
                    $clientXml = $httpClient.GetStringAsync("https://www.speedtest.net/speedtest-config.php").GetAwaiter().GetResult()
                    $xmlDoc = [xml]$clientXml
                    $cIsp = $xmlDoc.settings.client.isp

                    $serversJson = $httpClient.GetStringAsync("https://www.speedtest.net/api/js/servers?engine=js").GetAwaiter().GetResult()
                    $targetServer = ($serversJson | ConvertFrom-Json) | Select-Object -First 1

                    if ($targetServer) {
                        $baseUrl = $targetServer.url -replace '/upload\.php$', ''
                        $pings = [System.Collections.Generic.List[double]]::new()
                        for ($p = 0; $p -lt 4; $p++) {
                            Start-Sleep -Milliseconds 40
                            $swP = [System.Diagnostics.Stopwatch]::StartNew()
                            try {
                                $pResp = $httpClient.GetStringAsync("$baseUrl/latency.txt").GetAwaiter().GetResult()
                                $swP.Stop()
                                if ($pResp -match "test=test") { $pings.Add([math]::Round($swP.Elapsed.TotalMilliseconds, 1)) }
                            } catch { $swP.Stop() }
                        }

                        $avgP = if ($pings.Count -gt 0) { [math]::Round(($pings | Measure-Object -Average).Average, 1) } else { 0 }
                        $jitt = 0.0
                        if ($pings.Count -gt 1) {
                            $diffs = for ($idx = 1; $idx -lt $pings.Count; $idx++) { [math]::Abs($pings[$idx] - $pings[$idx - 1]) }
                            $jitt = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
                        }

                        $dlSw = [System.Diagnostics.Stopwatch]::StartNew()
                        $dlBytes = 0
                        try {
                            $dlData = $httpClient.GetByteArrayAsync("$baseUrl/random4000x4000.jpg").GetAwaiter().GetResult()
                            $dlSw.Stop()
                            $dlBytes = $dlData.Length
                        } catch { $dlSw.Stop() }
                        # Ookla sunuculari artik random4000x4000.jpg (ve /download?size=) icin HTTP 500
                        # donuyor (olculdu); indirme 0 bayt kalir ve sonuc 0.0 Mbps olurdu. O zaman indirme
                        # Cloudflare'den olculur ve motor adi bunu acikca soyler.
                        $dlEngine = "Ookla Dogrudan Altyapi"
                        if ($dlBytes -eq 0) {
                            $dlSw = [System.Diagnostics.Stopwatch]::StartNew()
                            try {
                                $dlData = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=25000000").GetAwaiter().GetResult()
                                $dlSw.Stop()
                                $dlBytes = $dlData.Length
                                $dlEngine = "Ookla sunucusu (ping) + Cloudflare (indirme)"
                            } catch { $dlSw.Stop() }
                        }
                        $dlMbps = if ($dlSw.Elapsed.TotalSeconds -gt 0 -and $dlBytes -gt 0) {
                            [math]::Round((($dlBytes * 8) / 1000000) / $dlSw.Elapsed.TotalSeconds, 2)
                        } else { $null }

                        if ($dlMbps -and $dlMbps -gt 0) {
                            $ooklaResult = [pscustomobject]@{
                                Status       = "Success"
                                Engine       = $dlEngine
                                Server       = "$($targetServer.sponsor) ($($targetServer.name))"
                                ISP          = $cIsp
                                PingMs       = $avgP
                                JitterMs     = $jitt
                                DownloadMbps = $dlMbps
                                UploadMbps   = $null
                            }
                        }
                    }
                } catch { Write-Verbose ("Ookla hiz testi yedek motoru basarisiz: " + $_.Exception.Message) }
            }

            if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
                Write-Host ("  | Sunucu    : {0} ({1})" -f $ooklaResult.Server, $ooklaResult.ISP) -ForegroundColor Green
                Write-Host ("  | Gecikme   : {0} ms (Jitter: +-{1} ms)" -f $ooklaResult.PingMs, $ooklaResult.JitterMs) -ForegroundColor Green
                Write-Host ("  | Indirme   : {0} Mbps  [{1} MB/s]" -f $ooklaResult.DownloadMbps, [math]::Round($ooklaResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
                if ($ooklaResult.UploadMbps -gt 0) {
                    Write-Host ("  | Yukleme   : {0} Mbps  [{1} MB/s]" -f $ooklaResult.UploadMbps, [math]::Round($ooklaResult.UploadMbps / 8, 2)) -ForegroundColor Magenta
                }
            } else {
                Write-Host "  [*] Ookla CLI/HTTP baglantisi aktif degil; Cloudflare & Fast.com motorlarina kesintisiz devrediliyor..." -ForegroundColor Cyan
            }
        }

        # ----------------------------------------------------------------------
        # 2. CLOUDFLARE SPEEDTEST (resmi motor yontemi; 5. motorla tek olcum)
        # Eskiden tek bir 20 MB istegin toplam suresi olculuyordu ve Waveform motoru ayri bir kopya halinde
        # ayni sondalari yeniden yapiyordu. Artik ikisi Invoke-KaanProfileCloudflareSpeed'in tek olcumunu paylasir.
        # ----------------------------------------------------------------------
        $cfSpeed = $null
        if ($runCloudflare) {
            if ($runOokla) { Start-Sleep -Milliseconds 600 }
            Write-Host "`n  [2/5] CLOUDFLARE SPEEDTEST (speed.cloudflare.com - resmi motor yontemi)" -ForegroundColor DarkCyan
            try {
                $cfSpeed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency:$runWaveform
            } catch {
                Write-Host "  [!] Cloudflare olcumu basarisiz: $($_.Exception.Message)" -ForegroundColor Yellow
            }
            if ($cfSpeed) {
                $cfResult = [pscustomobject]@{
                    Status       = "Success"
                    Engine       = $cfSpeed.Engine
                    Colo         = $cfSpeed.Colo
                    PingMs       = $cfSpeed.PingMs
                    JitterMs     = $cfSpeed.JitterMs
                    DownloadMbps = $cfSpeed.DownloadMbps
                    UploadMbps   = $cfSpeed.UploadMbps
                }
                $mbpsText = { param($v) if ($null -eq $v) { 'olculemedi' } else { "{0} Mbps  [{1} MB/s]" -f $v, [math]::Round($v / 8, 2) } }
                Write-Host ("  | Edge Ping : {0} ms (Jitter: +-{1} ms){2}" -f $cfResult.PingMs, $cfResult.JitterMs, $(if ($cfResult.Colo) { "  [$($cfResult.Colo)]" })) -ForegroundColor Green
                Write-Host ("  | Indirme   : {0}" -f (& $mbpsText $cfResult.DownloadMbps)) -ForegroundColor Cyan
                Write-Host ("  | Yukleme   : {0}" -f (& $mbpsText $cfResult.UploadMbps)) -ForegroundColor Magenta
                if ($cfSpeed.RateLimited) {
                    Write-Host "  [!] Cloudflare istek sinirina takildi (HTTP 429); eksik olcumler icin birkac dakika sonra tekrar deneyin." -ForegroundColor Yellow
                }
            }
        }

        # ----------------------------------------------------------------------
        # 3. FAST.COM (Netflix Open Connect CDN)
        # ----------------------------------------------------------------------
        if ($runFast -and $httpClient) {
            if ($runOokla -or $runCloudflare) { Start-Sleep -Milliseconds 600 }
            Write-Host "`n  [3/5] FAST.COM (Netflix Open Connect CDN - Throttling Tespiti)" -ForegroundColor DarkCyan

            # Dinamik token cikarma ve alternatif token havuzu
            $fastTokens = [System.Collections.Generic.List[string]]::new()
            try {
                $fHtml = $httpClient.GetStringAsync("https://fast.com").GetAwaiter().GetResult()
                if ($fHtml -cmatch 'app-([a-zA-Z0-9]+)\.js') {
                    $jsCode = $httpClient.GetStringAsync("https://fast.com/$($matches[0])").GetAwaiter().GetResult()
                    if ($jsCode -cmatch 'token:"([a-zA-Z0-9_-]+)"') { $fastTokens.Add($matches[1]) }
                }
            } catch {
                Write-KaanProfileTrace -Scope "FastCom" -Message "Fast.com dinamik token alinamadi: $($_.Exception.Message)"
            }
            foreach ($fbToken in @("YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm", "dG9rZW46IldYVjR5ZkJBNVgi")) {
                if (-not $fastTokens.Contains($fbToken)) { $fastTokens.Add($fbToken) }
            }

            $fastDlMbps = 0.0
            $fastServerName = "Netflix Open Connect (OCA)"
            $targets = @()

            try {
                foreach ($fToken in $fastTokens) {
                    try {
                        $fastApiUrl = "https://api.fast.com/netflix/speedtest/v2?https=true&token=$fToken&urlCount=4"
                        $fastJson = $httpClient.GetStringAsync($fastApiUrl).GetAwaiter().GetResult()
                        $parsed = @(($fastJson | ConvertFrom-Json).targets)
                        if ($parsed -and $parsed.Count -gt 0) {
                            $targets = $parsed
                            break
                        }
                    } catch {
                        Write-KaanProfileTrace -Scope "FastCom" -Message "Fast.com API sorgusu basarisiz: $($_.Exception.Message)"
                    }
                }

                if ($targets.Count -gt 0) {
                    Write-Host "  * Netflix OCA dugumunden video akisi olculuyor..." -ForegroundColor Gray
                    $fastSamples = [System.Collections.Generic.List[double]]::new()
                    $fastBuffer = [byte[]]::new(262144)

                    # Birden fazla CDN uc noktasi sirayla denenir; 403 veya 500 alirsa sonraki dugume gecer
                    foreach ($tObj in $targets) {
                        $targetUrl = $tObj.url
                        if ([string]::IsNullOrWhiteSpace($targetUrl)) { continue }
                        $tUri = [System.Uri]$targetUrl
                        $fastServerName = "Netflix OCA ($($tUri.Host))"

                        try { $null = $httpClient.GetByteArrayAsync("$targetUrl&range=0-2047").GetAwaiter().GetResult() } catch { Write-Verbose ("Fast.com on isinma istegi basarisiz: " + $_.Exception.Message) }

                        $cdnOk = $true
                        :fastSets foreach ($fastSet in @(@(1000000, 4), @(10000000, 4), @(25000000, 3))) {
                            for ($fn = 0; $fn -lt $fastSet[1]; $fn++) {
                                try {
                                    $fastResp = $httpClient.GetAsync("$targetUrl&range=0-$($fastSet[0] - 1)", [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
                                    try {
                                        if (-not $fastResp.IsSuccessStatusCode) {
                                            Write-KaanProfileTrace -Scope "FastCom" -Message "OCA $($tUri.Host) HTTP $([int]$fastResp.StatusCode) dondu, alternatif dugume geciliyor."
                                            $cdnOk = $false
                                            break fastSets
                                        }
                                        $fastStream = $fastResp.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                                        $fastSw = [System.Diagnostics.Stopwatch]::StartNew()
                                        $fastBytes = 0L
                                        while (($fastRead = $fastStream.Read($fastBuffer, 0, $fastBuffer.Length)) -gt 0) { $fastBytes += $fastRead }
                                        $fastMs = $fastSw.Elapsed.TotalMilliseconds
                                    } finally { $fastResp.Dispose() }
                                    if ($fastMs -ge 10 -and $fastBytes -gt 0) { $fastSamples.Add(($fastBytes * 8.0) / ($fastMs / 1000.0) / 1000000.0) }
                                    if ($fastMs -ge 1000) { break fastSets }
                                } catch {
                                    Write-KaanProfileTrace -Scope "FastCom" -Message "Fast.com akis istegi: $($_.Exception.Message)"
                                    $cdnOk = $false
                                    break fastSets
                                }
                            }
                        }
                        if ($cdnOk -and $fastSamples.Count -gt 0) { break }
                    }

                    $fastP90 = Get-KaanProfilePercentile -Values $fastSamples.ToArray() -Percentile 0.9
                    if ($null -ne $fastP90) { $fastDlMbps = [math]::Round($fastP90, 2) }
                } else {
                    Write-Host "  [!] Fast.com API uclarina ulasilamadi; test kilitlenmeden devam ediliyor." -ForegroundColor DarkGray
                }

                $throttleRatio = $null
                $baseDl = if ($cfResult -and $cfResult.DownloadMbps -gt 0) { $cfResult.DownloadMbps } else { 0.0 }
                if ($fastDlMbps -le 0) {
                    $throttleStatus = "Netflix CDN hizi olculemedi"
                } elseif ($baseDl -gt 0) {
                    $throttleRatio = [math]::Round(($fastDlMbps / $baseDl) * 100, 1)
                    $ratioText = '%{0}' -f $throttleRatio
                    if ($throttleRatio -ge 75) {
                        $throttleStatus = "Kisitlama YOK (Tam Hiz - $ratioText)"
                    } elseif ($throttleRatio -ge 50) {
                        $throttleStatus = "Hafif Peering Farki ($ratioText)"
                    } else {
                        $throttleStatus = "UYARI: Video Throttling Tespiti! ($ratioText)"
                    }
                } else {
                    $throttleStatus = "Netflix CDN hizi: {0} Mbps (karsilastirma icin Cloudflare olcumu yok)" -f $fastDlMbps
                }

                $fastResult = [pscustomobject]@{
                    Status          = if ($fastDlMbps -gt 0) { "Success" } else { "Failed" }
                    Engine          = "Fast.com (Netflix CDN)"
                    Server          = $fastServerName
                    DownloadMbps    = if ($fastDlMbps -gt 0) { $fastDlMbps } else { $null }
                    ThrottlingRatio = if ($null -ne $throttleRatio) { '%{0}' -f $throttleRatio } else { "--" }
                    ThrottlingGrade = $throttleStatus
                }

                Write-Host ("  | OCA Dugu  : {0}" -f $fastResult.Server) -ForegroundColor Green
                $fastDlText = if ($fastResult.DownloadMbps) { "{0} Mbps  [{1} MB/s]" -f $fastResult.DownloadMbps, [math]::Round($fastResult.DownloadMbps / 8, 2) } else { "olculemedi" }
                Write-Host ("  | Akis Hizi : {0}" -f $fastDlText) -ForegroundColor $(if ($fastResult.DownloadMbps) { "Cyan" } else { "Yellow" })
                Write-Host ("  | Throttling: {0}" -f $fastResult.ThrottlingGrade) -ForegroundColor $(if ($null -eq $throttleRatio) { "DarkGray" } elseif ($throttleRatio -ge 75) { "Green" } elseif ($throttleRatio -ge 50) { "Yellow" } else { "Red" })
            } catch {
                Write-Host "  [!] Fast.com testi hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }

        # ----------------------------------------------------------------------
        # 4. PINGZERO (paralel gecikme, jitter ve kayip)
        # ----------------------------------------------------------------------
        if ($runPing) {
            Write-Host "`n  [4/5] PINGZERO (Paralel Gecikme, Jitter & Kayip Motoru)" -ForegroundColor DarkCyan
            # Hemen once bir yuk testi calistiysa modem kuyrugu (bufferbloat) bir sure dolu kalir: ilk tur her
            # hedefte 150-200 ms gelip jitter'i sisiriyordu (olculdu). Kuyrugun bosalmasi beklenir.
            if ($runCloudflare -or $runFast -or $runOokla) { Start-Sleep -Milliseconds 2000 }
            $latencyTargets = [System.Collections.Generic.List[object]]::new()
            foreach ($gw in @(Get-KaanProfileDefaultGateway | Select-Object -First 1)) { $latencyTargets.Add([pscustomobject]@{ Name = "Ag Gecidi (yerel)"; Address = $gw; Local = $true }) }
            foreach ($t in @(
                @{ Name = "Cloudflare Edge";       Address = "1.1.1.1" },
                @{ Name = "Google Public DNS";     Address = "8.8.8.8" },
                @{ Name = "Riot Games TR (Ist.)";  Address = "104.160.143.212" },
                @{ Name = "Valve CS2 (Viyana)";    Address = "146.66.155.1" },
                @{ Name = "Valve CS2 (Frankfurt)"; Address = "155.133.226.1" },
                @{ Name = "Blizzard EU Hub";       Address = "185.60.112.157" }
            )) { $latencyTargets.Add([pscustomobject]@{ Name = $t.Name; Address = $t.Address; Local = $false }) }

            $latency = @(Measure-KaanProfileLatency -Target $latencyTargets.ToArray() -Count 10 -TimeoutMs 1000 -IntervalMs 100)
            Write-Host ("  {0,-22} {1,-16} {2,7} {3,7} {4,7} {5,8} {6,6}" -f "HEDEF", "ADRES", "MIN", "ORT", "MAKS", "JITTER", "KAYIP") -ForegroundColor Gray
            Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
            $fmt = { param($v) if ($null -eq $v) { '--' } else { '{0:0.#}' -f $v } }
            foreach ($row in $latency) {
                $color = if ($row.Replies -eq 0) { 'Red' } elseif ($row.LossPct -gt 0 -or $row.JitterMs -gt 10) { 'Yellow' } else { 'Green' }
                Write-Host ("  {0,-22} {1,-16} {2,7} {3,7} {4,7} {5,8} {6,5}%" -f $row.Name, $row.Address, (& $fmt $row.MinMs), (& $fmt $row.AvgMs), (& $fmt $row.MaxMs), (& $fmt $row.JitterMs), $row.LossPct) -ForegroundColor $color
            }

            # Ag gecidi her zaman en yakindir; en iyi sunucu ve not uzak hedeflerden secilir
            $remote = @($latency | Where-Object { $_.Replies -gt 0 -and $_.Address -notin @($latencyTargets | Where-Object Local | ForEach-Object Address) })
            $best = $remote | Sort-Object AvgMs | Select-Object -First 1
            $lowestPing = if ($best) { $best.MinMs } else { 9999.0 }
            $avgGamePing = if ($remote.Count) { [math]::Round(($remote | Measure-Object -Property AvgMs -Average).Average, 1) } else { 0.0 }
            $gameJitter = if ($best -and $null -ne $best.JitterMs) { $best.JitterMs } else { 0.0 }

            # Graded on the server's average, not its single best echo
            $gradePing = if ($best) { $best.AvgMs } else { 9999.0 }
            $gamingGrade = if ($gradePing -lt 25) { "Kusursuz (E-Spor / Turnuva Duzeyi)" }
                           elseif ($gradePing -lt 50) { "Cok Iyi (Akici Rekabetci Oyun)" }
                           elseif ($gradePing -lt 85) { "Orta (Kabul Edilebilir Gecikme)" }
                           else { "Yuksek (Takilma Riski)" }

            $pingResult = [pscustomobject]@{
                Status      = if ($best) { "Success" } else { "Failed" }
                Engine      = "PingZero Parallel Latency Engine"
                BestPingMs  = $lowestPing
                BestHub     = if ($best) { $best.Name } else { "" }
                AvgPingMs   = $avgGamePing
                JitterMs    = $gameJitter
                GamingGrade = $gamingGrade
                Targets     = $latency
            }

            Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
            if ($best) {
                Write-Host ("  | En Iyi Sunucu : {0} - ort. {1} ms, jitter +-{2} ms" -f $best.Name, $best.AvgMs, $gameJitter) -ForegroundColor Green
                Write-Host ("  | E-Spor Durumu : {0}" -f $gamingGrade) -ForegroundColor Cyan
            } else {
                Write-Host "  | Uzak hedeflerin hicbiri ICMP yanitlamadi (guvenlik duvari ya da baglanti yok)." -ForegroundColor Yellow
            }
        }

        # ----------------------------------------------------------------------
        # 5. WAVEFORM BUFFERBLOAT (yuk altinda gecikme; 2. motor calistiysa onun olcumu kullanilir)
        # ----------------------------------------------------------------------
        if ($runWaveform) {
            Write-Host "`n  [5/5] WAVEFORM BUFFERBLOAT (Yuk Altinda Gecikme Sondalari)" -ForegroundColor DarkCyan
            Write-Host "   Referans: https://www.waveform.com/tools/bufferbloat" -ForegroundColor DarkGray
            # 2. motor calisip basarisiz olduysa (ornegin 429) yuk altinda gecikme zaten onun icindeydi;
            # ikinci bir deneme ayni sinira 21 istek daha gonderirdi
            if (-not $cfSpeed -and -not $runCloudflare) {
                try {
                    $cfSpeed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency -SkipBandwidth
                } catch {
                    Write-Host "  [!] Bufferbloat olcumu basarisiz: $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }
            if ($cfSpeed) {
                $waveformResult = ConvertTo-KaanProfileWaveformResult -Speed $cfSpeed
                Write-KaanProfileBufferbloatReport -Result $waveformResult
            }
        }

    } finally {
        if ($httpClient) { $httpClient.Dispose() }
    }

    # --------------------------------------------------------------------------
    # 5'LI BUYUK CAPRAZ DOGRULAMA HUD TABLOSU
    # --------------------------------------------------------------------------
    if ($runAll) {
        Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   5'LI CAPRAZ DOGRULAMA AG KALITESI VE PERFORMANS TABLOSU" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ("  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}" -f "BENCHMARK MOTORU", "PING (MS)", "JITTER", "INDIRME (Mbps)", "YUKLEME / NOT") -ForegroundColor Gray
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

        # Hucreler -f ile, yani kulture gore (tr-TR'de 4,3 ms): "$(...)" araya InvariantCulture ile 4.3 yaziyordu
        # ve tablo, ustundeki bolumlerle farkli ondalik ayiraci kullaniyordu. Olculemeyen deger '--'.
        $cell = { param($Value, [string]$Format) if ($null -eq $Value -or "$Value" -eq '') { '--' } else { $Format -f $Value } }
        $row = "  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}"
        if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
            Write-Host ($row -f "1. Ookla Speedtest", (& $cell $ooklaResult.PingMs '{0} ms'), (& $cell $ooklaResult.JitterMs '+-{0} ms'), (& $cell $ooklaResult.DownloadMbps '{0} Mbps'), $(if ($ooklaResult.UploadMbps -gt 0) { & $cell $ooklaResult.UploadMbps '{0} Mbps' } else { "Tamamlandi" })) -ForegroundColor Green
        } else {
            Write-Host ($row -f "1. Ookla Speedtest", "--", "--", "--", "Devredildi") -ForegroundColor DarkGray
        }
        if ($cfResult -and $cfResult.Status -eq "Success") {
            Write-Host ($row -f "2. Cloudflare Edge", (& $cell $cfResult.PingMs '{0} ms'), (& $cell $cfResult.JitterMs '+-{0} ms'), (& $cell $cfResult.DownloadMbps '{0} Mbps'), (& $cell $cfResult.UploadMbps '{0} Mbps')) -ForegroundColor Cyan
        } else {
            Write-Host ($row -f "2. Cloudflare Edge", "--", "--", "--", "Olculemedi") -ForegroundColor DarkGray
        }
        if ($fastResult -and $fastResult.Status -eq "Success" -and $fastResult.DownloadMbps) {
            Write-Host ($row -f "3. Fast.com (Netflix)", "OCA Akis", "--", (& $cell $fastResult.DownloadMbps '{0} Mbps'), "Video CDN") -ForegroundColor Magenta
        } else {
            Write-Host ($row -f "3. Fast.com (Netflix)", "OCA Akis", "--", "--", "Olculemedi") -ForegroundColor DarkGray
        }
        if ($pingResult -and $pingResult.Status -eq "Success") {
            Write-Host ($row -f "4. PingZero (E-Spor)", (& $cell $pingResult.BestPingMs '{0} ms'), (& $cell $pingResult.JitterMs '+-{0} ms'), "--", "$($pingResult.GamingGrade)") -ForegroundColor Yellow
        } else {
            Write-Host ($row -f "4. PingZero (E-Spor)", "--", "--", "--", "Olculemedi") -ForegroundColor DarkGray
        }
        if ($waveformResult -and $waveformResult.Status -eq "Success") {
            Write-Host ($row -f "5. Waveform Buffer", (& $cell $waveformResult.UnloadedPingMs '{0} ms'), (& $cell $waveformResult.JitterMs '+-{0} ms'), (& $cell $waveformResult.DownloadMbps '{0} Mbps'), "Grade: $($waveformResult.Grade)") -ForegroundColor Green
        } else {
            Write-Host ($row -f "5. Waveform Buffer", "--", "--", "--", "Olculemedi") -ForegroundColor DarkGray
        }

        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [SENTEZ & HUCRESEL TESPITLER]" -ForegroundColor DarkCyan
        if ($ooklaResult -and $ooklaResult.DownloadMbps) {
            Write-Host ("  * Ham Kapasite  : {0} Mbps indirme ({1})" -f $ooklaResult.DownloadMbps, $ooklaResult.ISP) -ForegroundColor Green
        }
        if ($waveformResult) {
            Write-Host ("  * Bufferbloat   : [ {0} ] - Indirme Farki: {1}, Yukleme Farki: {2}" -f $waveformResult.Grade, $waveformResult.DownloadDeltaMs, $waveformResult.UploadDeltaMs) -ForegroundColor Yellow
        }
        if ($fastResult) {
            Write-Host ("  * Streaming/OCA : {0}" -f $fastResult.ThrottlingGrade) -ForegroundColor Cyan
        }
        if ($pingResult -and $pingResult.Status -eq "Success") {
            Write-Host ("  * Rekabetci Oyun: En iyi sunucu {0} ms ({1})" -f $pingResult.BestPingMs, $pingResult.BestHub) -ForegroundColor Green
        }
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""
    }

    if ($Json) {
        return [pscustomobject]@{
            Ookla      = $ooklaResult
            Cloudflare = $cfResult
            FastCom    = $fastResult
            PingZero   = $pingResult
            Waveform   = $waveformResult
        }
    }
}

function global:hiz         { hiz-capraz @args }
function global:hizcapraz   { hiz-capraz @args }

function global:fast        { hiz-capraz -FastOnly @args }

# ==============================================================================
#  WAVEFORM BUFFERBLOAT TEST MOTORU (CLI & Web)
#  Referans: https://www.waveform.com/tools/bufferbloat
# ==============================================================================
function global:waveform {
    <#
    .SYNOPSIS
        Waveform Bufferbloat Testini (https://www.waveform.com/tools/bufferbloat) CLI uzerinde calistirir.
    .DESCRIPTION
        Waveform'un test metodolojisini terminale tasir:
        1. Yuksuz temel gecikme & jitter (sunucu isleme suresi dusulmus medyan)
        2. Indirme ve yukleme hizi (Cloudflare resmi motor yontemi, 90. yuzdelik)
        3. Hat 4 paralel akisla doyurulurken ayri baglantidan gecikme sondalari (indirme ve yukleme artisi)
        4. A+, A, B, C, D, F notu (Get-KaanProfileBufferbloatGrade)
        Olcum hiz-capraz ile ayni motoru (Invoke-KaanProfileCloudflareSpeed) kullanir; eskiden bu komut
        hiz-capraz'in 5. motorunun ~200 satirlik bir kopyasiydi.
        -Web anahtari ile dogrudan resmi Waveform web sayfasini tarayicida acar.
    #>
    [CmdletBinding()]
    param(
        [switch]$Web,
        [switch]$Browser,
        [switch]$Json,
        [switch]$Quiet,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )

    if ($Web -or $Browser) {
        Write-Host "  * Waveform Bufferbloat resmi web araci tarayicida aciliyor..." -ForegroundColor Cyan
        Start-Process "https://www.waveform.com/tools/bufferbloat"
        return
    }

    if (-not $Quiet) {
        Write-Host ""
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   WAVEFORM BUFFERBLOAT TESTI (CLI)" -ForegroundColor White
        Write-Host "   Referans: https://www.waveform.com/tools/bufferbloat" -ForegroundColor DarkCyan
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
    }

    try {
        $speed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency -Quiet:$Quiet
    } catch {
        Write-Host "  [HATA] Bufferbloat olcumu basarisiz: $($_.Exception.Message)" -ForegroundColor Red
        return
    }
    $result = ConvertTo-KaanProfileWaveformResult -Speed $speed
    Write-KaanProfileBufferbloatReport -Result $result -Detailed
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""

    if ($Json) {
        return [pscustomobject]@{
            Grade                = $result.Grade
            GradeExplanation     = $result.GradeText
            UnloadedPingMs       = $result.UnloadedPingMs
            JitterMs             = $result.JitterMs
            DownloadMbps         = $result.DownloadMbps
            DownloadLoadedPingMs = $result.LoadedDownloadPingMs
            DownloadDeltaMs      = $speed.DownloadDeltaMs
            UploadMbps           = $result.UploadMbps
            UploadLoadedPingMs   = $result.LoadedUploadPingMs
            UploadDeltaMs        = $speed.UploadDeltaMs
            WebUrl               = "https://www.waveform.com/tools/bufferbloat"
            Timestamp            = (Get-Date).ToString("o")
        }
    }
}

function global:waveform-cli  { waveform @args }

function global:waveform-test { waveform @args }

function global:bufferbloat {
    <#
    .SYNOPSIS
        Bufferbloat olcumunu calistirir (Waveform metodolojisi veya Cloudflare).
    #>
    # Anahtarlar acikca iletilir: eskiden kalan argumanlar [string[]] olarak aktariliyordu ve '-Json' hedefte
    # anahtar degil konumsal bir metin olup hata veriyordu (Sonnet incelemesinde bulundu).
    [CmdletBinding()]
    param(
        [switch]$Cross,
        [switch]$Json,
        [switch]$Web
    )
    if ($Cross) {
        # Yalniz -CloudflareOnly yuk altinda gecikme olcmez: "bufferbloat -Cross" bufferbloat'i hic olcmuyordu.
        # Capraz dogrulama: Cloudflare hiz motoru ve Waveform yuk-altinda-gecikme motoru birlikte.
        hiz-capraz -CloudflareOnly -WaveformOnly -Json:$Json -Web:$Web
    } else {
        waveform -Json:$Json -Web:$Web
    }
}

# ==============================================================================
#  TRACERATE: Gelismis Python/Rich Ag, Bufferbloat ve Yonlendirme Teshisi
#  Referans: https://github.com/rushil-b-patel/tracerate
# ==============================================================================
function global:tracerate {
    <#
    .SYNOPSIS
        tracerate (CLI) ag ve bufferbloat tani motorunu calistirir.
    .DESCRIPTION
        Jitter, DNS gecikmesi, bufferbloat ve edge routing analizi yapar.
        Windows cp1254 Türkçe konsolunda Unicode/charmap hatasi olusmamasi
        icin ortam degiskenlerini otomatik olarak UTF-8 olarak yapilandirir.
        tracerate yoksa PyPI'dan kurulumu yalniz -Install ile yapilir: eskiden komut, ucuncu taraf bir
        paketi sormadan indirip kuruyordu.
    .PARAMETER Install
        tracerate bulunamazsa 'pip install --upgrade tracerate' ile kurar.
    #>
    [CmdletBinding()]
    param(
        [switch]$Install,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )

    $env:PYTHONUTF8 = '1'
    $env:PYTHONIOENCODING = 'utf-8'

    $tracerateCmd = Get-Command tracerate.exe, tracerate -ErrorAction SilentlyContinue
    $tracerateExe = if ($tracerateCmd) { $tracerateCmd.Source } else { $null }

    if (-not $tracerateExe) {
        $candidatePaths = @(
            "$env:LOCALAPPDATA\Programs\Python\Python313\Scripts\tracerate.exe",
            "$env:LOCALAPPDATA\Programs\Python\Python312\Scripts\tracerate.exe",
            "$env:LOCALAPPDATA\Programs\Python\Python311\Scripts\tracerate.exe",
            "$env:APPDATA\Python\Python313\Scripts\tracerate.exe",
            "$env:ProgramFiles\Python313\Scripts\tracerate.exe"
        )
        foreach ($p in $candidatePaths) {
            if (Test-Path -LiteralPath $p) { $tracerateExe = $p; break }
        }
    }

    if (-not $tracerateExe) {
        $py = Get-Command python.exe, py.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($py -and -not $Install) {
            Write-Host "  [!] tracerate kurulu degil. PyPI'dan kurmak icin: tracerate -Install" -ForegroundColor Yellow
            Write-Host "      Yerel alternatif (kurulum gerektirmez): hiz-capraz -WaveformOnly" -ForegroundColor DarkGray
            return
        }
        if ($py) {
            Write-Host "  * tracerate bulunamadi; pip uzerinden kuruluyor (-Install)..." -ForegroundColor Yellow
            try {
                & $py.Source -m pip install --upgrade tracerate | Out-Null
                # Kurulumun yazdigi Scripts klasoru Python'a sorulur (sistem ve kullanici kurulumu);
                # eskiden yalniz Python 3.13'un sabit yoluna bakiliyordu. Kod cift tirnaksizdir: 5.1
                # yerel programa giden argumandaki " isaretlerini kacirmaz.
                $scriptDirs = @(& $py.Source -c "import sysconfig,os;print(sysconfig.get_path('scripts'));print(sysconfig.get_path('scripts',os.name+'_user'))" 2>$null)
                foreach ($dir in @($scriptDirs | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })) {
                    $cand = Join-Path ([string]$dir).Trim() 'tracerate.exe'
                    if (Test-Path -LiteralPath $cand -PathType Leaf) { $tracerateExe = $cand; break }
                }
                if (-not $tracerateExe) {
                    $onPath = Get-Command -Name tracerate.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($onPath) { $tracerateExe = $onPath.Source }
                }
            } catch { Write-Verbose ("tracerate.exe Python Scripts dizininden bulunamadi: " + $_.Exception.Message) }
        }
    }

    if ($tracerateExe -and (Test-Path -LiteralPath $tracerateExe)) {
        if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
            & $tracerateExe @RemainingArgs
        } else {
            & $tracerateExe --quick
        }
    } else {
        Write-Host "  [!] tracerate calistirilamadi. Python ve 'pip install tracerate' gereklidir." -ForegroundColor Red
        Write-Host "  * Alternatif olarak yerel motoru calistirabilirsiniz: waveform veya speedtest" -ForegroundColor Cyan
    }
}

function global:trace-rate    { tracerate @args }

function global:pongspeedtest {
    <#
    .SYNOPSIS
        Ping-pong gecikme ve ag test motorunu calistirir (pingzero & tracerate).
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )
    Write-Host "  * Pong/Ping-Roundtrip Oyun ve Ag Testi Baslatiliyor..." -ForegroundColor Cyan
    if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
        pingzero @RemainingArgs
    } else {
        pingzero
    }
}

# ==============================================================================
#  SPEEDTEST: Resmi Ookla Speedtest CLI Dogrudan Calistirici
# ==============================================================================
function global:speedtest {
    <#
    .SYNOPSIS
        Resmi Ookla Speedtest CLI istemcisini dogrudan calistirir; bulunamazsa Cloudflare/Fast.com capraz testine devreder.
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$CliArgs
    )

    $speedtestCmd = Get-Command speedtest.exe -ErrorAction SilentlyContinue
    $speedtestExe = if ($speedtestCmd) { $speedtestCmd.Source } else { $null }
    if (-not $speedtestExe) {
        $candidates = @(
            "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe",
            "$env:ProgramFiles\Speedtest\speedtest.exe",
            "$env:LOCALAPPDATA\Programs\speedtest\speedtest.exe"
        )
        foreach ($cand in $candidates) {
            if (Test-Path -LiteralPath $cand) { $speedtestExe = $cand; break }
        }
    }

    $executed = $false
    if ($speedtestExe -and (Test-Path -LiteralPath $speedtestExe)) {
        if (Test-BinaryTrust -Path $speedtestExe -ExpectedPublisher "*Ookla*") {
            try {
                if ($CliArgs -and $CliArgs.Count -gt 0) {
                    & $speedtestExe @CliArgs
                } else {
                    & $speedtestExe --accept-license --accept-gdpr
                }
                $executed = ($LASTEXITCODE -eq 0)
            } catch {
                Write-Host "  [!] Ookla Speedtest CLI calistirma hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        } else {
            Write-Host "  [!] Ookla Speedtest CLI dogrulanamadi; Cloudflare & Fast.com motoruna devrediliyor..." -ForegroundColor Yellow
        }
    }

    if (-not $executed) {
        Write-Host "  [*] Ookla CLI aktif degil; 5 motorlu capraz ag ve hiz testine (hiz-capraz) otomatik devrediliyor..." -ForegroundColor Cyan
        hiz-capraz
    }
}

function global:speedtest-cli { speedtest @args }

function global:dnstest {
    <#
    .SYNOPSIS
        Mevcut sistem DNS'i ile NextDNS (DoH), Cloudflare (DoH), Google (DoH) ve AdGuard sunucularini test eder.
    #>
    [CmdletBinding()]
    param(
        [string]$Domain = "google.com",
        [string]$NextDnsProfileId = $env:KAANUTIL_NEXTDNS_PROFILE_ID
    )

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   [DNSTEST] DNS & DOH COZUMLEME VE GECIKME TESTI ({0})" -f $Domain) -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $dohEndpoints = @(
        @{ Name = "Mevcut Sistem DNS"; Type = "System" }
        @{ Name = "Cloudflare DoH"; Url = "https://cloudflare-dns.com/dns-query?name=$Domain&type=A" }
        @{ Name = "Quad9 DoH"; Url = "https://dns.quad9.net:5053/dns-query?name=$Domain&type=A" }
        @{ Name = "Google DoH"; Url = "https://dns.google/resolve?name=$Domain&type=A" }
        @{ Name = "AdGuard DoH"; Url = "https://dns.adguard-dns.com/dns-query?name=$Domain&type=A" }
    )
    if (-not [string]::IsNullOrWhiteSpace($NextDnsProfileId)) {
        $dohEndpoints += @{ Name = "NextDNS ($NextDnsProfileId DoH)"; Url = "https://dns.nextdns.io/$NextDnsProfileId/dns-query?name=$Domain&type=A" }
    }

    foreach ($ep in $dohEndpoints) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $ipStr = "Cozulemedi"
        try {
            if ($ep.Type -eq "System") {
                $addrs = [System.Net.Dns]::GetHostAddresses($Domain)
                if ($addrs -and $addrs.Count -gt 0) { $ipStr = $addrs[0].IPAddressToString }
            } else {
                $headers = @{ "Accept" = "application/dns-json" }
                $res = Invoke-RestMethod -Uri $ep.Url -Headers $headers -TimeoutSec 4 -ErrorAction Stop
                if ($res -and $res.Answer -and $res.Answer.Count -gt 0) {
                    $answer = ($res.Answer | Where-Object { $_.type -eq 1 -or $_.type -eq 28 } | Select-Object -First 1)
                    if ($answer) { $ipStr = $answer.data }
                }
            }
        } catch { Write-KaanProfileTrace -Scope "DnsBench" -Message "Cozumleyici yanit vermedi ($Domain): $($_.Exception.Message)" }
        $sw.Stop()

        $isOk = ($ipStr -ne "Cozulemedi")
        $color = if ($isOk) { [ConsoleColor]::Green } else { [ConsoleColor]::Red }
        Write-Host ("  | {0,-22} : {1,-26} ({2} ms)" -f $ep.Name, $ipStr, [math]::Round($sw.Elapsed.TotalMilliseconds, 1)) -ForegroundColor $color
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:dns-test { dnstest @args }

# DNS SIZINTI VE COZUMLEYICI DENETIMI (dnsleak / dnsleaktest)
function global:dnsleaktest {
    <#
    .SYNOPSIS
        DNS recursor sızıntılarını, NextDNS DoH şifreleme durumunu ve aktif çözümleyicileri test eder.
    #>
    [CmdletBinding()]
    param([string]$Domain = "google.com")

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DNSLEAK] DNS SIZINTI VE RECURSOR DENETIMI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    # 1. Yerel Ag Bagdastiricisi DNS Yapilandirmasi
    Write-Host "  * Ag bagdastiricisi DNS ayarlari inceleniyor..." -ForegroundColor DarkGray
    try {
        Get-DnsClientServerAddress -ErrorAction SilentlyContinue | Where-Object { $_.ServerAddresses.Count -gt 0 -and $_.InterfaceAlias -notmatch "Loopback|Default Switch" } | ForEach-Object {
            $alias = $_.InterfaceAlias
            $addrs = ($_.ServerAddresses | Where-Object { $_ -notmatch "^fec0:" -and $_ -notmatch "^fe80:" }) -join ", "
            if ($addrs) {
                Write-Host ("  | {0,-18} : {1}" -f $alias, $addrs) -ForegroundColor Gray
            }
        }
    } catch { Write-Verbose ("Ag bagdastiricisi DNS adresleri alinamadi: " + $_.Exception.Message) }

    # 2. NextDNS Dogrudan Teshis & DoH Denetimi
    Write-Host "`n  * NextDNS DoH / Sifreli DNS durumu teshis ediliyor..." -ForegroundColor DarkGray
    $nextDnsInfo = $null
    try {
        $nextDnsInfo = Invoke-RestMethod -Uri "https://test.nextdns.io" -TimeoutSec 4 -ErrorAction Stop
    } catch {
        try {
            $resp = Invoke-WebRequest -Uri "https://test.nextdns.io" -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop; try { $html = if ($resp) { $resp.Content } else { "" } } finally { if ($resp -is [IDisposable]) { $resp.Dispose() } }
            $nextDnsMatch = [regex]::Match($html, 'https://([a-z0-9]+\.test\.nextdns\.io)/', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
            if ($nextDnsMatch.Success) {
                $nextDnsInfo = Invoke-RestMethod -Uri $nextDnsMatch.Value -TimeoutSec 3 -ErrorAction Stop
            }
        } catch { Write-Verbose ("NextDNS yedek teshis sorgusu basarisiz: " + $_.Exception.Message) }
    }

    if ($nextDnsInfo -and $nextDnsInfo.status -eq "ok") {
        $protoColor = if ($nextDnsInfo.protocol -in @("DOH", "DOT", "DOQ")) { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow }
        Write-Host ("  | NextDNS Durumu   : AKTIF ({0})" -f $nextDnsInfo.server) -ForegroundColor Green
        Write-Host ("  | Sifreli Protokol : {0}" -f $nextDnsInfo.protocol) -ForegroundColor $protoColor
        if ($nextDnsInfo.profile) {
            Write-Host ("  | Profil Kimligi   : {0}" -f $nextDnsInfo.profile) -ForegroundColor Cyan
        }
    } else {
        Write-Host "  | NextDNS Durumu   : Dogrudan bagli degil veya standart DNS aktif." -ForegroundColor Yellow
    }

    # 3. Canli Recursor Sizinti Sondalari (Akamai & Google Global Anycast Probes)
    Write-Host "`n  * Canli DNS recursor sunucu sizinti sondalari calistiriliyor..." -ForegroundColor DarkGray
    $uniqueIps = [System.Collections.Generic.HashSet[string]]::new()

    # Sonda 1: Google Authoritative Resolver Probe
    try {
        $probeGoogle = Resolve-DnsName -Name "o-o.myaddr.l.google.com" -Type TXT -ErrorAction Stop | Select-Object -ExpandProperty Strings
        foreach ($s in $probeGoogle) {
            if ($s -match "([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})") {
                $uniqueIps.Add($Matches[1]) | Out-Null
            }
        }
    } catch { Write-Verbose ("Google DNS sizinti sondasi basarisiz: " + $_.Exception.Message) }

    # Sonda 2: Akamai Authoritative Resolver Probe
    try {
        $probeAkamai = Resolve-DnsName -Name "whoami.ds.akahelp.net" -Type TXT -ErrorAction Stop | Select-Object -ExpandProperty Strings
        for ($i = 0; $i -lt $probeAkamai.Count; $i++) {
            if ($probeAkamai[$i] -eq "ns" -and ($i + 1) -lt $probeAkamai.Count) {
                $nsIp = $probeAkamai[$i + 1]
                if ($nsIp -match "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$") {
                    $uniqueIps.Add($nsIp) | Out-Null
                }
            }
        }
    } catch { Write-Verbose ("Akamai DNS sizinti sondasi basarisiz: " + $_.Exception.Message) }

    # Sonda 3: Hizli dnsleaktest.com (2 sn sessiz deneme)
    try {
        $testId = [System.Guid]::NewGuid().ToString("N")
        $body = @{ identifiers = @($testId) } | ConvertTo-Json -Compress -Depth 4
        $init = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/identifiers" -Method Post -Body $body -ContentType "application/json" -TimeoutSec 2 -ErrorAction Stop
        if ($init) {
            $null = [System.Net.Dns]::GetHostAddresses("$testId.test.dnsleaktest.com")
            $qBody = @{ queries = @($testId) } | ConvertTo-Json -Compress -Depth 4
            $leakRes = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/servers-for-result" -Method Post -Body $qBody -ContentType "application/json" -TimeoutSec 3 -ErrorAction Stop
            if ($leakRes) {
                foreach ($srv in $leakRes) {
                    if ($srv.ip_address) { $uniqueIps.Add([string]$srv.ip_address) | Out-Null }
                }
            }
        }
    } catch {
        # Failover Sonda 3B: bash.ws DNS Leak API (macvk/dnsleaktest)
        try {
            $bashId = (Invoke-RestMethod -Uri "https://bash.ws/id" -TimeoutSec 4).Trim()
            if ($bashId) {
                1..6 | ForEach-Object { try { $null = [System.Net.Dns]::GetHostAddresses("$($_).$bashId.bash.ws") } catch { Write-Verbose ("bash.ws DNS sondasi cozumlenemedi: " + $_.Exception.Message) } }
                Start-Sleep -Milliseconds 300
                $bashData = Invoke-RestMethod -Uri "https://bash.ws/dnsleak/test/${bashId}?json" -TimeoutSec 5
                foreach ($item in $bashData) {
                    if ($item.type -eq 'dns' -and $item.ip) { $uniqueIps.Add([string]$item.ip) | Out-Null }
                }
            }
        } catch { Write-Verbose ("bash.ws DNS sizinti testi basarisiz: " + $_.Exception.Message) }
    }

    if ($uniqueIps.Count -eq 0) {
        Write-Host "  [UYARI] Recursor sunucu sorgulanamadi; internet baglantinizi denetleyin." -ForegroundColor Yellow
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""
        return
    }

    Write-Host ""
    Write-Host ("  {0,-18} {1,-30} {2}" -f "RECURSOR IP", "HOSTNAME (PTR)", "SAGLAYICI / DURUM") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    $leakDetected = $false
    $knownSecureCount = 0

    foreach ($ip in $uniqueIps) {
        $ptr = try { [System.Net.Dns]::GetHostEntry($ip).HostName } catch { "PTR Kaydi Yok" }
        $provider = "Bilinmeyen Cozumleyici"
        $statusColor = [ConsoleColor]::White

        # DIKKAT: buraya "$nextDnsInfo.status -eq 'ok'" gibi IP'DEN BAGIMSIZ bir kosul
        # EKLEME. Oyle bir kosul listedeki HER cozumleyiciyi -- gercek bir ISS
        # recursor'unu bile -- NextDNS sayar. Olculdu: NextDNS aktifken
        # dns.ttnet.com.tr ve ns1.superonline.net dahil 3/3 girdi "NextDNS" olarak
        # siniflandi, knownSecureCount=3/3, leakDetected=False ve ekrana
        # "[GUVENLI / SIZINTI YOK]" yazildi -- yani GERCEK bir sizinti gizlendi.
        # Siniflandirma YALNIZCA bu girdinin kendi IP'sine / PTR'sine bakmalidir.
        if ($ptr -like "*nextdns*" -or $ip -in @("45.90.28.0", "45.90.30.0", "45.11.106.155")) {
            $provider = "NextDNS Anycast Resolver"
            $statusColor = [ConsoleColor]::Green
            $knownSecureCount++
        } elseif ($ptr -like "*cloudflare*" -or $ptr -like "*one.one*" -or $ip -in @("1.1.1.1", "1.0.0.1")) {
            $provider = "Cloudflare DNS Resolver"
            $statusColor = [ConsoleColor]::Green
            $knownSecureCount++
        } elseif ($ptr -like "*google*" -or $ip -in @("8.8.8.8", "8.8.4.4")) {
            $provider = "Google Public DNS"
            $statusColor = [ConsoleColor]::Cyan
            $knownSecureCount++
        } elseif ($ptr -like "*quad9*" -or $ip -in @("9.9.9.9", "149.112.112.112")) {
            $provider = "Quad9 Secure DNS"
            $statusColor = [ConsoleColor]::Green
            $knownSecureCount++
        } elseif ([regex]::IsMatch([string]$ptr, "ttnet|turktelekom|superonline|vodafone|turknet|sol\.net|kablonet", 'IgnoreCase, CultureInvariant')) {
            $provider = "YEREL ISS COZUMLEYICISI (SIZINTI)"
            $statusColor = [ConsoleColor]::Red
            $leakDetected = $true
        }

        Write-Host ("  {0,-18} {1,-30} {2}" -f $ip, $ptr, $provider) -ForegroundColor $statusColor
    }

    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    if ($leakDetected) {
        Write-Host "  [KRITIK SIZINTI] Yerel ISS recursor sunuculari tespit edildi! DNS sorgulariniz servis saglayiciniz tarafindan izlenebilir." -ForegroundColor Red
    } elseif ($knownSecureCount -eq $uniqueIps.Count) {
        # "sifreli" DEME: bu sonda sifrelemeyi HIC olcmez, yalnizca recursor'un KIM
        # oldugunu tespit eder. Sifreleme bilgisi sadece NextDNS teshisi yanit
        # verdiyse (protocol alani) bilinir; onun disinda iddia edilemez.
        Write-Host ("  [ISS SIZINTISI YOK] Tespit edilen {0} recursor'un tamami taninan genel cozumleyici; yerel ISS sunucusu gorulmedi." -f $uniqueIps.Count) -ForegroundColor Green
        if ($nextDnsInfo -and $nextDnsInfo.protocol) {
            Write-Host ("  [BILGI] NextDNS teshisine gore aktif protokol: {0} (yalnizca bu bacak icin olculdu)." -f $nextDnsInfo.protocol) -ForegroundColor DarkGray
        } else {
            Write-Host "  [BILGI] Sifreleme durumu bu sondayla OLCULMEDI." -ForegroundColor DarkGray
        }
    } else {
        Write-Host ("  [BILGI] {0} adet recursor sunucu tespit edildi." -f $uniqueIps.Count) -ForegroundColor Yellow
    }

    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:dnsleak { dnsleaktest }

function global:dns     { dnsleaktest }

# PINGZERO: Rekabetci Oyun Sunuculari (CS2, Valorant, TR, EU) Ping ve Jitter Testi
function global:pingzero {
    <#
    .SYNOPSIS
        Riot Games, Valve CS2, Blizzard, Cloudflare ve Google sunucularina canli gecikme ve jitter olcer.
    .NOTES
        Gelismis fonksiyon (CmdletBinding) DEGIL: pongspeedtest kalan argumanlarini buraya iletir;
        param() argumani reddeder ve 'pongspeedtest x' hata verirdi.
    #>
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [PINGZERO] REKABETCI OYUN SUNUCULARI GECIKME & JITTER TESTI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $targets = @(
        @{ Server = "104.160.143.212"; Region = "Riot Games (TR Istanbul Gateway)" }
        @{ Server = "146.66.155.1";    Region = "Valve CS2 (Viyana Hub)" }
        @{ Server = "155.133.226.1";   Region = "Valve CS2 (Frankfurt Hub)" }
        @{ Server = "185.60.112.157";  Region = "Blizzard Battle.net (EU Hub)" }
        @{ Server = "1.1.1.1";         Region = "Cloudflare Edge (Anycast)" }
        @{ Server = "8.8.8.8";         Region = "Google Public DNS (Global)" }
    )

    $pingCount = 10
    if ($args -and $args.Count -gt 0) {
        for ($i = 0; $i -lt $args.Count; $i++) {
            $argStr = "$($args[$i])"
            if ($argStr -match '^-*Count$' -and ($i + 1) -lt $args.Count) {
                $cVal = 0
                if ([int]::TryParse("$($args[$i + 1])", [ref]$cVal) -and $cVal -gt 0) {
                    $pingCount = [math]::Min($cVal, 100)
                }
            } elseif ($argStr -match '^\d+$') {
                $cVal = [int]$argStr
                if ($cVal -gt 0) { $pingCount = [math]::Min($cVal, 100) }
            }
        }
    }

    Write-Host ("  {0,-38} {1,-10} {2,-10} {3}" -f "BOLGE / SUNUCU", "PING (MS)", "JITTER", "KAYIP") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    # Eskiden sirali: hedef basina 3 yanki, 2 sn zaman asimi; yanit vermeyen tek sunucu 6 sn, alti sunucu
    # en kotu 36 sn surerdi ve jitter 3 ornekten cikardi. hiz-capraz'in paralel motoru tum hedeflere ayni
    # anda $pingCount yanki gonderir; sessiz bir hedef ilk uc turdan sonra beklenmez.
    $rows = @(Measure-KaanProfileLatency -Target @($targets | ForEach-Object { [pscustomobject]@{ Name = $_.Region; Address = $_.Server } }) -Count $pingCount -TimeoutMs 1000 -IntervalMs 100)
    foreach ($row in $rows) {
        if ($row.Replies -gt 0) {
            $color = if ($row.AvgMs -lt 35) { [ConsoleColor]::Green } elseif ($row.AvgMs -lt 75) { [ConsoleColor]::Yellow } else { [ConsoleColor]::Red }
            $jitterText = if ($null -ne $row.JitterMs) { "+-$($row.JitterMs) ms" } else { '--' }
            Write-Host ("  {0,-38} {1,-10} {2,-10} %{3} Loss" -f $row.Name, "$($row.AvgMs) ms", $jitterText, $row.LossPct) -ForegroundColor $color
        } else {
            Write-Host ("  {0,-38} {1,-10} {2,-10} %100 Loss" -f $row.Name, "Zaman Asimi", "--") -ForegroundColor Red
        }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:oyunping { pingzero @args }

# PORTLAR / SUPHE: Acik Dinleme Portlarini ve Surecleri Listeler
function global:portlar {
    <#
    .SYNOPSIS
        Acik dinleme portlarini ve surecleri listeler.
    #>
    [CmdletBinding()]
    param()
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Yellow
    Write-Host "   [PORTLAR] ACIK AG DINLEME PORTLARI & SUREC TABLOSU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Yellow

    $procMap = @{}
    Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $procMap[$_.Id] = $_.ProcessName }

    $listeners = [System.Collections.Generic.List[object]]::new()
    if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
        Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
            $pName = if ($procMap.ContainsKey([int]$_.OwningProcess)) { $procMap[[int]$_.OwningProcess] } else { "Bilinmiyor" }
            $scope = if ($_.LocalAddress -in @("127.0.0.1", "::1")) { "Yerel (Localhost)" } else { "TUM AG (Disa Acik)" }
            $listeners.Add([pscustomobject]@{ Proto = "TCP"; Port = [int]$_.LocalPort; Address = $_.LocalAddress; PID = $_.OwningProcess; Process = $pName; Scope = $scope })
        }
    }
    $sorted = @($listeners | Sort-Object Port)
    Write-Host ("  {0,-5} {1,-7} {2,-18} {3,-8} {4,-22} {5}" -f "PROTO", "PORT", "YEREL ADRES", "PID", "ISLEM", "KAPSAM") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
    foreach ($item in $sorted) {
        $color = if ($item.Scope -like "*TUM AG*") { [ConsoleColor]::Yellow } else { [ConsoleColor]::Green }
        Write-Host ("  {0,-5} {1,-7} {2,-18} {3,-8} {4,-22} {5}" -f $item.Proto, $item.Port, $item.Address, $item.PID, $item.Process, $item.Scope) -ForegroundColor $color
    }
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("  Toplam Dinleyici: {0}" -f $sorted.Count) -ForegroundColor Cyan
    Write-Host "  ==========================================================================" -ForegroundColor Yellow
    Write-Host ""
}

function global:suphe        { portlar }

function global:ports        { portlar }

function global:acik-portlar { portlar }

# Port ve Ag Araclar (findport / killport / flushdns / myip)
function global:killport {
    [CmdletBinding()]
    param(
        # Tab: yalniz BU oturumun sureclerinin dinledigi portlar. killport sahibini sormadan zorla
        # sonlandirir; 135 (RpcSs), lsass ya da wininit portlarini onermek bir Enter ile sistemi
        # yeniden baslatmaya ya da mavi ekrana goturebilirdi. (Yalniz Tab'a basildiginda okunur.)
        [Parameter(Mandatory = $true, Position = 0)]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) Get-KaanProfileListeningPort -WordToComplete $wordToComplete -CurrentSessionOnly })]
        [int]$Port
    )
    $conns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
    if ($conns.Count -eq 0) {
        Write-Host "  Port $Port uzerinde dinleyen aktif surec bulunamadi." -ForegroundColor Green
        return
    }
    $conns | ForEach-Object {
        $procId = [int]$_.OwningProcess
        if ($procId -gt 4) {
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            Write-Host ("  [OK] Port {0} kullanan PID {1} sonlandirildi." -f $Port, $procId) -ForegroundColor Green
        } else {
            Write-Warning "Sistem cekirdek islemi (PID <= 4) korunuyor, sonlandirilamaz."
        }
    }
}

function global:findport {
    [CmdletBinding()]
    param(
        # Boru hatti: 80, 443 | findport ya da Get-NetTCPConnection nesneleri (LocalPort). Tab: dinlenen portlar.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('LocalPort')]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) Get-KaanProfileListeningPort -WordToComplete $wordToComplete })]
        [int]$Port
    )
    begin {
        # Get-NetTCPConnection | findport ayni portu IPv4 ve IPv6 icin ayri ayri getirir; her port bir kez sorgulanir
        $seenPorts = New-Object 'System.Collections.Generic.HashSet[int]'
    }
    process {
        if (-not $seenPorts.Add($Port)) { return }
        $conns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
        if ($conns.Count -eq 0) { Write-Host "  Port $Port uzerinde dinleyen surec yok." -ForegroundColor Green; return }
        foreach ($c in $conns) {
            $p = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue
            Write-Host ("  Port {0} -> PID: {1} ({2})" -f $Port, $c.OwningProcess, $(if ($p) { $p.ProcessName } else { 'Bilinmiyor' })) -ForegroundColor Cyan
        }
    }
}

function global:Get-KaanProfileListeningPort {
    <#
    .SYNOPSIS
        killport / findport icin Tab tamamlamasi: dinlenen yerel TCP portlari, kucukten buyuge.
    .DESCRIPTION
        Yalniz Tab'a basildiginda calisir (CIM sorgusu); profil acilisinda hicbir sey okunmaz.
    .PARAMETER CurrentSessionOnly
        Yalniz bu oturumun sureclerine ait portlar (killport icin). Oturum 0'daki hizmetler
        (RpcSs, lsass, wininit) onerilmez.
    #>
    [CmdletBinding()]
    param(
        [string]$WordToComplete = '',
        [switch]$CurrentSessionOnly
    )
    $connections = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue)
    if ($CurrentSessionOnly) {
        $session = (Get-Process -Id $PID).SessionId
        $connections = @($connections | Where-Object {
                $owner = Get-Process -Id ([int]$_.OwningProcess) -ErrorAction SilentlyContinue
                $owner -and $owner.SessionId -eq $session
            })
    }
    @($connections | ForEach-Object { [int]$_.LocalPort }) |
        Sort-Object -Unique | Where-Object { "$_".StartsWith($WordToComplete, [StringComparison]::Ordinal) } | ForEach-Object { "$_" }
}

function global:flushdns {
    [CmdletBinding()]
    param()
    try {
        Clear-DnsClientCache -ErrorAction Stop
        Write-Host "  [OK] DNS onbellegi temizlendi." -ForegroundColor Green
    } catch {
        # DnsClient modulu yoksa ya da cagri reddedilirse Windows'un kendi araci denenir
        $reason = $_.Exception.Message
        $null = ipconfig.exe /flushdns
        if ($LASTEXITCODE -eq 0) {
            Write-Host "  [OK] DNS onbellegi temizlendi (ipconfig /flushdns)." -ForegroundColor Green
        } else {
            Write-Warning "DNS onbellegi temizlenemedi: $reason"
        }
    }
}

function global:dns-temizle { flushdns }

function global:myip {
    [CmdletBinding()]
    param()
    # Yerel adresler: kullanimdaki (Preferred) IPv4'ler, geri dongu ve APIPA (169.254) haric.
    # Varsayilan rotanin gectigi bagdastirici isaretlenir: internete cikan odur.
    $defaultIndexes = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.InterfaceIndex })
    $localAddresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object {
            [string]$_.AddressState -eq 'Preferred' -and $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*'
        } | Sort-Object { $defaultIndexes -notcontains [int]$_.InterfaceIndex }, InterfaceAlias)
    if ($localAddresses.Count -eq 0) {
        Write-Host "  | Yerel IP      : etkin IPv4 adresi yok" -ForegroundColor Yellow
    }
    foreach ($address in $localAddresses) {
        $mark = if ($defaultIndexes -contains [int]$address.InterfaceIndex) { '  (varsayilan)' } else { '' }
        Write-Host ("  | Yerel IP      : {0}/{1}  {2}{3}" -f $address.IPAddress, $address.PrefixLength, $address.InterfaceAlias, $mark) -ForegroundColor Cyan
    }

    try {
        $ip = Invoke-RestMethod -Uri "https://ipinfo.io/json" -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
        Write-Host ("  | Dis IP (WAN) : {0} ({1}, {2})" -f $ip.ip, $ip.city, $ip.org) -ForegroundColor Green
    } catch {
        try {
            $ip2 = (Invoke-RestMethod -Uri "https://api.ipify.org?format=json" -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop).ip
            Write-Host ("  | Dis IP (WAN) : {0}" -f $ip2) -ForegroundColor Green
        } catch {
            Write-Warning "Dis IP bilgisi alinamadi."
        }
    }
}

function global:benim-ip { myip }


# --- BEGIN ARSENIK-CLI SYNC: NETWORK ---
# Source: arsenik-cli (local:2fe8b73) via tools/Sync-KaanProfile.ps1
function global:nextdns-durum {
    <#
    .SYNOPSIS
        Salt-okunur NextDNS canli DoH/DoT, CLI servisi, Windows DoH ve yerel kasa durum panosu.
    #>
    [CmdletBinding()]
    param(
        [switch]$Json,
        [ValidateRange(1, 30)]
        [int]$TimeoutSec = 6
    )

    if (-not $Json -and -not $global:ArsenikUiLoaded) {
        $uiPath = Join-Path $PSScriptRoot 'ui.ps1'
        if (Test-Path -LiteralPath $uiPath) { . $uiPath }
    }

    $ndInfo = $null
    try {
        $ndInfo = Invoke-RestMethod -Uri 'https://test.nextdns.io/' -Headers @{ Accept = 'application/json' } -TimeoutSec $TimeoutSec -ErrorAction Stop
    } catch { $null = $_ }

    $isOk = ($null -ne $ndInfo -and $ndInfo.status -eq 'ok')
    $cliCmd = Get-Command -Name 'nextdns' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $cliStatus = 'Kurulu degil'
    if ($cliCmd) {
        try {
            $rawCli = (& $cliCmd.Source status 2>&1 | Out-String).Trim()
            $cliStatus = if ($rawCli) { $rawCli } else { 'kurulu' }
        } catch { $cliStatus = 'durum okunamadi' }
    }

    $dohList = @()
    try {
        $dohList = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue | Where-Object { $_.AutoUpgrade -eq $true -and $_.DohTemplate -like '*nextdns.io*' })
    } catch { $null = $_ }

    $vaultPath = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'winutil\nextdns-config.json' } else { '' }
    $vaultPresent = $false
    $apiKeySaved = $false
    $vaultReadable = $false
    if ($vaultPath -and (Test-Path -LiteralPath $vaultPath -PathType Leaf)) {
        $vaultPresent = $true
        try {
            $meta = [IO.File]::ReadAllText($vaultPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
            $apiKeySaved = ($null -ne $meta.PSObject.Properties['ApiKeyProtected'] -and -not [string]::IsNullOrWhiteSpace([string]$meta.ApiKeyProtected))
            $vaultReadable = $true
        } catch { $null = $_ }
    }

    if ($Json) {
        $ndObj = [ordered]@{
            Status          = if ($isOk) { 'ok' } else { 'unreachable' }
            Protocol        = if ($isOk) { [string]$ndInfo.protocol } else { $null }
            Server          = if ($isOk) { [string]$ndInfo.server } else { $null }
            Anycast         = if ($isOk) { [bool]$ndInfo.anycast } else { $null }
            ClientName      = if ($isOk -and $ndInfo.clientName) { [string]$ndInfo.clientName } else { $null }
            DeviceName      = if ($isOk -and $ndInfo.deviceName) { [string]$ndInfo.deviceName } else { $null }
            CliStatus       = $cliStatus
            WindowsDohCount = $dohList.Count
            VaultPresent    = $vaultPresent
            ApiKeySaved     = $apiKeySaved
        }
        return ($ndObj | ConvertTo-Json -Depth 3)
    }

    Write-ArsenikBanner -Title 'NEXTDNS DURUM | Canli DoH / CLI / Kasa' -Accent 'Cyan'

    Write-ArsenikSection -Title 'CANLI BAGLANTI (test.nextdns.io)' -Accent 'Blue'
    if ($isOk) {
        $protoOk = ($ndInfo.protocol -in @('DOH', 'DOT', 'DOQ'))
        Write-ArsenikKV -Key 'Durum'      -Value 'AKTIF (ok)' -ValueColor 'Green'
        Write-ArsenikKV -Key 'Protokol'   -Value ([string]$ndInfo.protocol) -ValueColor $(if ($protoOk) { 'Green' } else { 'Amber' })
        Write-ArsenikKV -Key 'Sunucu/PoP' -Value ("{0} (Anycast: {1})" -f $ndInfo.server, $ndInfo.anycast) -ValueColor 'Cyan'
        if ($ndInfo.clientName) { Write-ArsenikKV -Key 'Istemci' -Value ([string]$ndInfo.clientName) -ValueColor 'Text' }
        if ($ndInfo.deviceName) { Write-ArsenikKV -Key 'Cihaz'   -Value ([string]$ndInfo.deviceName) -ValueColor 'Text' }
    } else {
        Write-ArsenikKV -Key 'Durum' -Value 'ERISILEMEDI veya NextDNS aktif degil' -ValueColor 'Amber'
    }
    Write-ArsenikSectionEnd

    Write-ArsenikSection -Title 'NEXTDNS CLI & WINDOWS DOH' -Accent 'Purple'
    Write-ArsenikKV -Key 'NextDNS CLI' -Value $cliStatus -ValueColor $(if ($cliStatus -eq 'running') { 'Green' } elseif ($cliCmd) { 'Amber' } else { 'Muted' })
    Write-ArsenikKV -Key 'Windows DoH' -Value ("{0} aktif NextDNS sablonu" -f $dohList.Count) -ValueColor $(if ($dohList.Count -gt 0) { 'Green' } else { 'Amber' })

    if ($vaultPresent) {
        if ($vaultReadable) {
            Write-ArsenikKV -Key 'Yerel DPAPI Kasa' -Value ("Mevcut (API Anahtari: {0})" -f $(if ($apiKeySaved) { 'Sifreli Kayitli' } else { 'Yok' })) -ValueColor 'Green'
        } else {
            Write-ArsenikKV -Key 'Yerel DPAPI Kasa' -Value 'Okunamadi' -ValueColor 'Amber'
        }
    } else {
        Write-ArsenikKV -Key 'Yerel DPAPI Kasa' -Value 'Bulunamadi' -ValueColor 'Muted'
    }
    Write-ArsenikSectionEnd
    Write-Host ''
}

# --- END ARSENIK-CLI SYNC: NETWORK ---
#endregion

#region [6] Fast JSON Engine
# ==============================================================================
#  [6] FAST JSON ENGINE
#  jsonmin / jsonschema / fastjson (Python, jq).
# ==============================================================================

# ==============================================================================
#  FAST JSON ENGINE & PYTHON ARACLARI (jsonmin / jsonschema / fastjson)
# ==============================================================================
# jq varsa o kullanilir; yoksa Python (orjson kuruluysa orjson, degilse standart json).
# Dosya yolu Python koduna gomulmez, arguman olarak gecer.
function global:Invoke-KaanProfileJsonPython {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Code
    )
    # WindowsApps altindaki python.exe gercek Python degil, Microsoft Store'u acan bir kisayoldur
    $python = Get-Command -Name python.exe -CommandType Application -ErrorAction SilentlyContinue |
        Where-Object { $_.Source -notlike '*\WindowsApps\*' } | Select-Object -First 1
    if (-not $python) {
        Write-Warning "jq ya da Python bulunamadi. Kurmak icin: winget install jqlang.jq"
        return
    }
    # Python kodunda cift tirnak yok: Windows PowerShell 5.1 (ve PowerShell 7.3 oncesi) yerel
    # programa giden argumandaki " isaretlerini kacirmaz, kod bozulurdu. Tek tirnak sorun degildir.
    $prelude = @(
        'import sys'
        'sys.stdout.reconfigure(encoding=''utf-8'')'
        'try:'
        '    import orjson'
        '    load = orjson.loads'
        '    dump = lambda o, pretty: orjson.dumps(o, option=orjson.OPT_INDENT_2 if pretty else 0).decode()'
        'except ImportError:'
        '    import json'
        '    load = json.loads'
        '    dump = lambda o, pretty: json.dumps(o, indent=2 if pretty else None, separators=None if pretty else ('','', '':''), ensure_ascii=False)'
        'data = load(open(sys.argv[1], ''rb'').read())'
    ) -join "`n"
    $script = $prelude + "`n" + $Code
    & $python.Source -c $script $Path
}

function global:jsonmin {
    <#
    .SYNOPSIS
        JSON dosyasini tek satira sikistirir (bosluklari atar, minify).
    #>
    [CmdletBinding()]
    param(
        # Boru hatti: Get-ChildItem *.json | jsonmin. Tab: .json dosyalari ve klasorler.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName')]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) Get-KaanProfileJsonPathCompletion -WordToComplete $wordToComplete })]
        [string]$Path
    )
    process {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { Write-Error "Dosya bulunamadi: $Path"; return }
        if (Get-Command -Name jq.exe -CommandType Application -ErrorAction SilentlyContinue) {
            & jq.exe -c . $Path
        } else {
            Invoke-KaanProfileJsonPython -Path $Path -Code 'print(dump(data, False))'
        }
    }
}

function global:jsonschema {
    <#
    .SYNOPSIS
        Buyuk bir JSON dosyasinin yalniz anahtarlarini (semasini) gosterir; dizi ise ilk ogeninkini.
    #>
    [CmdletBinding()]
    param(
        # Boru hatti: Get-ChildItem *.json | jsonschema. Tab: .json dosyalari ve klasorler.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName')]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) Get-KaanProfileJsonPathCompletion -WordToComplete $wordToComplete })]
        [string]$Path
    )
    process {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { Write-Error "Dosya bulunamadi: $Path"; return }
        if (Get-Command -Name jq.exe -CommandType Application -ErrorAction SilentlyContinue) {
            # Filtrede cift tirnak yok: Windows PowerShell 5.1 yerel programa giden argumandaki " isaretlerini
            # kacirmaz ve 'type=="array"' jq'ya bozuk ulasirdi. arrays / objects ayni secimi tirnaksiz yapar.
            & jq.exe -c '(arrays | .[0] | keys), (objects | keys)' $Path
        } else {
            $code = @(
                'first = data[0] if isinstance(data, list) and data else data'
                'print(dump(sorted(first.keys()) if isinstance(first, dict) else [], False))'
            ) -join "`n"
            Invoke-KaanProfileJsonPython -Path $Path -Code $code
        }
    }
}

function global:fastjson {
    <#
    .SYNOPSIS
        JSON dosyasini jq ile sorgular (varsayilan '.': tamami, okunakli). jq yoksa dosyayi okunakli gosterir.
    #>
    [CmdletBinding()]
    param(
        # Boru hatti: Get-ChildItem *.json | fastjson -Query keys. Tab: .json dosyalari ve klasorler.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName')]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) Get-KaanProfileJsonPathCompletion -WordToComplete $wordToComplete })]
        [string]$Path,

        # Tab: sik kullanilan jq filtreleri
        [Parameter(Position = 1)]
        [ArgumentCompleter({
            param($commandName, $parameterName, $wordToComplete)
            @('.', 'keys', 'length', '.[]', '.[0]', 'to_entries', 'paths') | Where-Object { $_.StartsWith($wordToComplete, [StringComparison]::Ordinal) } | ForEach-Object { "'$_'" }
        })]
        [string]$Query = "."
    )
    process {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { Write-Error "Dosya bulunamadi: $Path"; return }
        if (Get-Command -Name jq.exe -CommandType Application -ErrorAction SilentlyContinue) {
            & jq.exe $Query $Path
        } else {
            if ($Query -ne '.') {
                Write-Warning "Sorgu ('$Query') icin jq gerekli (winget install jqlang.jq); dosyanin tamami gosteriliyor."
            }
            Invoke-KaanProfileJsonPython -Path $Path -Code 'print(dump(data, True))'
        }
    }
}

function global:Get-KaanProfileJsonPathCompletion {
    <#
    .SYNOPSIS
        jsonmin / jsonschema / fastjson -Path icin Tab tamamlamasi: .json dosyalari ve klasorler.
    .DESCRIPTION
        Ortak tek yardimci; uc komutun tamamlayicisi bunu cagirir. Yalniz Tab'a basildiginda calisir.
        Uzanti sirali (ordinal) karsilastirilir: tr-TR'de buyuk/kucuk harf donusumu 'I' harfini bozar.
    #>
    [CmdletBinding()]
    param([string]$WordToComplete = '')
    $word = $WordToComplete.Trim("'", '"')
    # Yazilan on ek aynen korunur (son ayraca kadar). Split-Path -Parent 'C:\a\b\' bir ust klasoru,
    # 'C:\a' verirdi ve oneriler yanlis klasore kayardi.
    $separatorIndex = $word.LastIndexOfAny([char[]]@('\', '/'))
    $prefix = if ($separatorIndex -ge 0) { $word.Substring(0, $separatorIndex + 1) } else { '' }
    # Joker deseni kullanilmaz: klasor -LiteralPath ile listelenir, adlar sirali onekle suzulur. '[' ile
    # baslayan bir ad desenle hata verirdi ya da (5.1'de kacirilmis desen) hic eslesmezdi.
    $leaf = $word.Substring($prefix.Length)
    $directory = if ($prefix) { $prefix } else { '.' }
    Get-ChildItem -LiteralPath $directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.Name.StartsWith($leaf, [StringComparison]::OrdinalIgnoreCase) } |
        Where-Object { $_.PSIsContainer -or [string]::Equals($_.Extension, '.json', [StringComparison]::OrdinalIgnoreCase) } |
        ForEach-Object {
            $text = $prefix + $_.Name
            if ($_.PSIsContainer) { $text += [IO.Path]::DirectorySeparatorChar }
            # Bosluk ya da PowerShell'in ayirdigi bir karakter (& ( ) ; , | < > { } @ # $ `) iceren ad tirnaklanir:
            # tirnaksiz 'R&D\x.json' 7'de arka plan isi baslatir, 'a(1)\x.json' uc arguman olurdu
            $completion = if ($text -match '[\s''`$&(){};,@#|<>]') { "'" + $text.Replace("'", "''") + "'" } else { $text }
            $kind = if ($_.PSIsContainer) { 'ProviderContainer' } else { 'ProviderItem' }
            [System.Management.Automation.CompletionResult]::new($completion, $text, $kind, $_.FullName)
        }
}

#endregion

#region [7] KaanUtil Lazy-Load Bridge
# ==============================================================================
#  [7] KAANUTIL LAZY-LOAD BRIDGE
#  KaanUtil kok dizini cozumleyici, Import-KaanProfileFunction ile istek uzerine yukleme, yonetici denetimi ve KaanUtil kisayollari (snapshot, rollback, dpi-durum, vpn-guard, ...), kaanutil / kaangui baslaticilari.
# ==============================================================================

function global:Get-KaanProfileShellFolder {
    # [Environment]::GetFolderPath yonlendirilmis (OneDrive) konumu verir; USERPROFILE\Desktop vermez.
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][ValidateSet('Desktop', 'MyDocuments')][string]$Name)
    try { return [Environment]::GetFolderPath($Name) } catch { return $null }
}

# -- KaanUtil Kök Dizin Çözümleyici (drivermanager, kaanutil, Import-KaanProfileFunction kullanir;
#    fonksiyonlar cagri aninda cozuldugu icin dosyadaki yeri onemli degildir)
function global:Get-KaanProfileRoot {
    [CmdletBinding()]
    param()
    # KAANUTIL_HOME ile ezilebilir; Desktop, Downloads, LocalAppData ve PSScriptRoot taranir.
    # Ilk VAR OLAN klasor degil, gercekten KaanUtil olan klasor dondurulur: profil
    # $PROFILE olarak kopyalandiginda $PSScriptRoot Documents\PowerShell olur ve var
    # oldugu icin secilirse Import-KaanProfileFunction "functions\ bulunamadi" der.
    $candidateDirs = @()
    if ($env:KAANUTIL_HOME) { $candidateDirs += $env:KAANUTIL_HOME }
    $candidateDirs += @(
        (Join-Path $env:USERPROFILE 'Desktop\KaanUtil'),
        (Join-Path $env:USERPROFILE 'Desktop\kaanutil'),
        (Join-Path $env:USERPROFILE 'Downloads\KaanUtil\KaanUtil'),
        (Join-Path $env:USERPROFILE 'Downloads\KaanUtil'),
        (Join-Path $env:USERPROFILE 'Desktop\Kaan Proje\kaanutil'),
        (Join-Path $env:LOCALAPPDATA 'KaanUtil')
    )
    # Masaustu / Belgeler OneDrive'a yonlendirilmis olabilir (OneDrive\Desktop, OneDrive\Masaüstü):
    # USERPROFILE\Desktop o zaman bos kalir. Kabuk klasoru gercek konumu verir.
    $shellDesktop = Get-KaanProfileShellFolder -Name 'Desktop'
    $shellDocuments = Get-KaanProfileShellFolder -Name 'MyDocuments'
    if (-not [string]::IsNullOrWhiteSpace($shellDesktop)) {
        $candidateDirs += @((Join-Path $shellDesktop 'KaanUtil'), (Join-Path $shellDesktop 'kaanutil'), (Join-Path $shellDesktop 'Kaan Proje\kaanutil'))
    }
    if (-not [string]::IsNullOrWhiteSpace($shellDocuments)) {
        $candidateDirs += (Join-Path $shellDocuments 'KaanUtil')
    }
    if ($PSScriptRoot) {
        $candidateDirs += $PSScriptRoot
        $candidateDirs += (Split-Path $PSScriptRoot -Parent)
    }
    foreach ($cand in $candidateDirs) {
        if (-not [string]::IsNullOrWhiteSpace($cand) -and (Test-Path -LiteralPath (Join-Path $cand 'functions') -PathType Container)) {
            return (Resolve-Path -LiteralPath $cand).Path
        }
    }
    foreach ($cand in $candidateDirs) {
        if (-not [string]::IsNullOrWhiteSpace($cand) -and (Test-Path -LiteralPath (Join-Path $cand 'Start-KaanUtil.ps1') -PathType Leaf)) {
            return (Resolve-Path -LiteralPath $cand).Path
        }
    }
    return $null
}

# ==============================================================================
#  KAANUTIL V2 ILERI DUZEY KOMUT KISAYOLLARI
# ==============================================================================
# Bu profil tek basina profile.ps1 olarak kopyalanir (ISO kurulumu, Ozellikler sekmesi); bu
# kisayollarin cagirdigi KaanUtil fonksiyonlari burada TANIMLI DEGILDIR ve onceki surumde her
# kabukta "komut bulunamadi" veriyordu. Ilk cagrida fonksiyon, cagirdigi KaanUtil
# fonksiyonlariyla birlikte KaanUtil klasorunun functions\ agacindan tek bir modul olarak
# yuklenir. Dosyalar derlenmis paketteki gibi metin olarak okunur.
function global:Import-KaanProfileFunction {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Name)

    if (Get-Command -Name $Name -CommandType Function -ErrorAction SilentlyContinue) { return $true }

    $root = Get-KaanProfileRoot
    $functionsDir = if ($root) { Join-Path $root 'functions' } else { $null }
    if (-not $functionsDir -or -not (Test-Path -LiteralPath $functionsDir -PathType Container)) {
        Write-Host "  [HATA] $Name icin KaanUtil kaynak klasoru (functions\) bulunamadi. KAANUTIL_HOME degiskenini KaanUtil klasorune ayarlayin." -ForegroundColor Red
        return $false
    }

    # Dizin: fonksiyon adi -> onu TANIMLAYAN dosya. Yalniz dosya adina bakmak yetmez: Set-KaanPolicyBundle
    # ve Get-KaanBackupRoot Invoke-KaanWindowsPolish.ps1 icinde, Test-KaanCensorshipStatus
    # Invoke-KaanZapretDpi.ps1 icindedir; dosya adi dizini bunlari cozemedigi icin gecikme-optimize,
    # sansur-tara ve recall-geri-al "taninmiyor" hatasiyla dusuyordu. Dosya adi yine onceliklidir.
    # Dizin oturum boyunca saklanir; aranan ad yoksa (yeni eklenmis dosya) bir kez yeniden kurulur.
    # OrdinalIgnoreCase: 5.1'de @{} anahtarlari tr-TR ile katlanir ve I/i iceren ad bulunamazdi.
    $buildIndex = {
        $map = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
        $files = @(Get-ChildItem -LiteralPath $functionsDir -Recurse -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
        foreach ($file in $files) { $map[$file.BaseName] = $file.FullName }
        $definition = [regex]::new('(?m)^[ \t]*function[ \t]+(?:global:|script:)?([A-Za-z][\w-]*)', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        foreach ($file in $files) {
            foreach ($match in $definition.Matches([IO.File]::ReadAllText($file.FullName))) {
                if (-not $map.ContainsKey($match.Groups[1].Value)) { $map[$match.Groups[1].Value] = $file.FullName }
            }
        }
        $global:KaanProfileFunctionIndex = [pscustomobject]@{ Root = $functionsDir; Map = $map }
    }
    $cache = $global:KaanProfileFunctionIndex
    if ($null -eq $cache -or -not [string]::Equals([string]$cache.Root, $functionsDir, [StringComparison]::OrdinalIgnoreCase) -or -not $cache.Map.ContainsKey($Name)) {
        & $buildIndex
    }
    $index = $global:KaanProfileFunctionIndex.Map
    if (-not $index.ContainsKey($Name)) {
        Write-Host "  [HATA] $Name bu KaanUtil klasorunde yok: $functionsDir" -ForegroundColor Red
        return $false
    }

    try {
        $sources = New-Object 'System.Collections.Generic.List[string]'
        $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $queue = New-Object 'System.Collections.Generic.Queue[string]'
        $queue.Enqueue($index[$Name])
        while ($queue.Count -gt 0) {
            $path = $queue.Dequeue()
            if (-not $seen.Add($path)) { continue }
            $text = [IO.File]::ReadAllText($path)
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors -and $parseErrors.Count -gt 0) { throw "$path ayristirilamadi: $($parseErrors[0].Message)" }
            $sources.Add($text)
            foreach ($command in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                $commandName = $command.GetCommandName()
                if ($commandName -and $index.ContainsKey($commandName)) { $queue.Enqueue($index[$commandName]) }
            }
        }

        $module = New-Module -Name "KaanUtil.$Name" -ArgumentList @($sources.ToArray(), $Name) -ScriptBlock {
            param([string[]]$Sources, [string]$Export)
            foreach ($source in $Sources) { . ([scriptblock]::Create($source)) }
            Export-ModuleMember -Function $Export
        }
        Import-Module -ModuleInfo $module -Global -Force
    } catch {
        Write-KaanProfileTrace -Scope "KaanCommand" -Message "$Name yuklenemedi: $($_.Exception.Message)"
        Write-Host "  [HATA] $Name yuklenemedi: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
    return [bool](Get-Command -Name $Name -CommandType Function -ErrorAction SilentlyContinue)
}

# snapshot ve rollback HKLM ve BCD'ye dokunur. Yonetici olmayan kabukta snapshot BCD degerlerini
# sessizce eksik birakir (sonraki rollback onlari geri getiremez), rollback ise her yazmada
# erisim hatasi verir; ikisi de once soyler. -DryRun yalniz okur ve her kabukta calisir.
function global:Test-KaanProfileElevated {
    [CmdletBinding()]
    param(
        [string]$Command,
        [object[]]$Arguments,
        [switch]$Quiet
    )
    if (-not $Quiet -and @($Arguments | Where-Object { [string]::Equals([string]$_, '-DryRun', [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { return $true }
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { return $true }
    if ($Quiet) { return $false }
    # Hata degil uyari: komut hicbir sey degistirmeden durur. Otomatik UAC istemi ACILMAZ;
    # betiklerde ve testlerde bekleyen bir istem kabugu kilitlerdi. Yukseltme acik bir secimdir.
    Write-Host "  [!] '$Command' yonetici kabugu ister; hicbir sey degistirilmedi. -DryRun ile onizleyebilirsiniz." -ForegroundColor Yellow
    Write-Host ("      Yonetici penceresinde calistirmak icin: yukselt $Command $($Arguments -join ' ')").TrimEnd() -ForegroundColor DarkGray
    Write-KaanProfileTrace -Scope "Elevation" -Message "$Command yonetici yetkisi olmadan cagrildi; calistirilmadi."
    return $false
}

function global:vbs-durum       { if (Import-KaanProfileFunction -Name 'Get-KaanVbsHvciStatus') { Get-KaanVbsHvciStatus @args } }

function global:qos-oyun        { if (Import-KaanProfileFunction -Name 'Set-KaanGamingQoS') { Set-KaanGamingQoS @args } }

function global:snapshot        { if ((Test-KaanProfileElevated -Command 'snapshot' -Arguments $args) -and (Import-KaanProfileFunction -Name 'New-KaanSystemSnapshot')) { New-KaanSystemSnapshot @args } }

function global:rollback        { if ((Test-KaanProfileElevated -Command 'rollback' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanSystemSnapshotV2')) { Restore-KaanSystemSnapshotV2 @args } }

function global:stealer-tara-v2 { if (Import-KaanProfileFunction -Name 'Invoke-KaanStealerSentryV2') { Invoke-KaanStealerSentryV2 @args } }

# DPI & Sansur Yonetimi
function global:dpi-durum {
    [CmdletBinding()]
    param()
    $svc = Get-Service -Name "GoodbyeDPI_KaanSuite" -ErrorAction SilentlyContinue
    $status = if ($svc) { [string]$svc.Status } else { "Kurulu Degil" }
    $driver = @(Get-Service -Name "WinDivert*" -ErrorAction SilentlyContinue)
    $driverStatus = if ($driver.Count -gt 0) { ($driver | ForEach-Object { "$($_.Name): $($_.Status)" }) -join ", " } else { "Yok" }
    $stateFile = "$env:ProgramData\KaanToolbox\GoodbyeDPI\kaan-dpi-state.json"
    $profileName = if (Test-Path $stateFile) {
        try { (Get-Content $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json).Profile } catch { "Bilinmiyor" }
    } else { "Bilinmiyor" }
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DPI & SANSUR DURUMU]" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   * GoodbyeDPI Servisi : {0}" -f $status) -ForegroundColor $(if ($status -eq 'Running') { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow })
    Write-Host ("   * WinDivert Surucusu : {0}" -f $driverStatus) -ForegroundColor DarkGray
    Write-Host ("   * Aktif ISP Profili  : {0}" -f $profileName) -ForegroundColor Cyan
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:sansur-tara {
    # Gelismis fonksiyon (CmdletBinding) DEGIL: dpi-tara argumanlarini buraya iletir; param()
    # argumani reddeder ve 'dpi-tara x' hata verirdi.
    # Cagrilan fonksiyonun kendisi yuklenir: Invoke-KaanZapretDpi yuklenip Test-KaanCensorshipStatus
    # cagrildiginda modul yalniz Invoke-KaanZapretDpi'yi disari verdigi icin komut bulunamiyordu.
    # KaanUtil klasoru yoksa profil kendi basina temel erisim testini yapar.
    if (Get-KaanProfileRoot) {
        if (Import-KaanProfileFunction -Name 'Test-KaanCensorshipStatus') {
            Write-Host "  [DPI] Filtrelenen uclara baglanti test ediliyor..." -ForegroundColor Cyan
            Test-KaanCensorshipStatus
        }
        return
    }
    Write-Host "  [DPI] KaanUtil klasoru yok; temel erisim testi yapiliyor (Discord, Roblox, ECH)..." -ForegroundColor Cyan
    $testEndpoints = @(
        @{ Name = "Discord Web"; Url = "https://discord.com" },
        @{ Name = "Roblox API"; Url = "https://www.roblox.com" },
        @{ Name = "Cloudflare ECH"; Url = "https://crypto.cloudflare.com/cdn-cgi/trace" }
    )
    foreach ($ep in $testEndpoints) {
        try {
            $resp = Invoke-WebRequest -Uri $ep.Url -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop
            Write-Host ("  | {0,-18} : ERISILEBILIR (HTTP {1})" -f $ep.Name, $resp.StatusCode) -ForegroundColor Green
        } catch {
            Write-Host ("  | {0,-18} : ENGELLENMIS / ZAMAN ASIMI" -f $ep.Name) -ForegroundColor Yellow
        }
    }
}

function global:dpi-tara { sansur-tara @args }

function global:dpi-baslat {
    # Eskiden yalniz $args denetleniyordu: profil adi param'a baglandigi icin yonetici ipucundan
    # duserdi ('yukselt dpi-baslat' varsayilan profili kurardi), -DryRun ise denetimi gecip
    # Install-KaanGoodbyeDpi'ye AKTARILMIYOR ve onizleme yerine gercek kurulum yapiliyordu.
    [CmdletBinding()]
    param(
        # Install-KaanGoodbyeDpi -Profile ile ayni liste (Tab tamamlar, yanlis ad hemen reddedilir)
        [ValidateSet("TurkTelekom", "TurkNet", "TurkNetTtl4", "Superonline", "SuperonlineAlt2", "SuperonlineAlt4", "Vodafone",
            "Millenicom", "Kablonet", "TurkiyeGenel", "Aggressive", "Minimal", "Auto-Select")]
        [string]$Profile = "TurkiyeGenel",
        [switch]$DryRun
    )
    $forwarded = @('-Profile', $Profile) + @(if ($DryRun) { '-DryRun' })
    if ((Test-KaanProfileElevated -Command 'dpi-baslat' -Arguments $forwarded) -and (Import-KaanProfileFunction -Name 'Install-KaanGoodbyeDpi')) {
        Install-KaanGoodbyeDpi -Profile $Profile -DryRun:$DryRun
    }
}

function global:dpi-durdur {
    if ((Test-KaanProfileElevated -Command 'dpi-durdur' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Remove-KaanGoodbyeDpi')) {
        Remove-KaanGoodbyeDpi
    }
}

# Gecikme & DPC & Donanim
function global:dpc-durum {
    if (Import-KaanProfileFunction -Name 'Get-KaanHardwareLatencyMetrics') {
        Get-KaanHardwareLatencyMetrics @args
    }
}

function global:latencymon { dpc-durum @args }

function global:msi-durum {
    if (Import-KaanProfileFunction -Name 'Get-KaanMsiDeviceList') {
        Get-KaanMsiDeviceList @args
    }
}

# Siber Guvenlik & Telemetri
function global:ransom-koru {
    if ((Test-KaanProfileElevated -Command 'ransom-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanRansomwareShield')) {
        Invoke-KaanRansomwareShield @args
    }
}

function global:ransom-geri-al {
    if ((Test-KaanProfileElevated -Command 'ransom-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanRansomwareShield')) {
        Undo-KaanRansomwareShield @args
    }
}

function global:lolbas-koru {
    if ((Test-KaanProfileElevated -Command 'lolbas-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanLolbasShield')) {
        Invoke-KaanLolbasShield @args
    }
}

function global:lolbas-geri-al {
    if ((Test-KaanProfileElevated -Command 'lolbas-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanLolbasShield')) {
        Undo-KaanLolbasShield @args
    }
}

function global:sysmon-durum {
    if (Import-KaanProfileFunction -Name 'Get-KaanSysmonStatus') {
        Get-KaanSysmonStatus @args
    }
}

function global:browser-koru {
    if (Import-KaanProfileFunction -Name 'Invoke-KaanBrowserSessionShield') {
        Invoke-KaanBrowserSessionShield @args
    }
}

function global:browser-geri-al {
    if ((Test-KaanProfileElevated -Command 'browser-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanBrowserSessionShield')) {
        Undo-KaanBrowserSessionShield @args
    }
}

function global:canary-koru {
    if ((Test-KaanProfileElevated -Command 'canary-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanCanaryShield')) {
        Invoke-KaanCanaryShield @args
    }
}

function global:canary-geri-al {
    if ((Test-KaanProfileElevated -Command 'canary-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanCanaryShield')) {
        Undo-KaanCanaryShield @args
    }
}

function global:vpn-guard-baslat {
    if ((Test-KaanProfileElevated -Command 'vpn-guard-baslat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Register-KaanVpnGuard')) {
        Register-KaanVpnGuard @args
    }
}

function global:vpn-guard-kapat {
    if ((Test-KaanProfileElevated -Command 'vpn-guard-kapat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanVpnGuard')) {
        Undo-KaanVpnGuard @args
    }
}

function global:recall-koru {
    if ((Test-KaanProfileElevated -Command 'recall-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanRecallShield')) {
        Invoke-KaanRecallShield @args
    }
}

function global:recall-geri-al {
    if ((Test-KaanProfileElevated -Command 'recall-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanRecallShield')) {
        Undo-KaanRecallShield @args
    }
}

function global:msi-ayarla {
    if ((Test-KaanProfileElevated -Command 'msi-ayarla' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Enable-KaanMsiMode')) {
        Enable-KaanMsiMode -Priority "High" @args
    }
}

function global:msi-geri-al {
    if ((Test-KaanProfileElevated -Command 'msi-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanMsiMode')) {
        Restore-KaanMsiMode @args
    }
}

function global:gecikme-optimize {
    if ((Test-KaanProfileElevated -Command 'gecikme-optimize' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Set-KaanGamingLatency')) {
        Set-KaanGamingLatency @args
    }
}

function global:gecikme-opt { gecikme-optimize @args }

function global:gecikme-geri-al {
    if ((Test-KaanProfileElevated -Command 'gecikme-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanGamingLatency')) {
        Undo-KaanGamingLatency @args
    }
}

function global:telemetri-kapat {
    if ((Test-KaanProfileElevated -Command 'telemetri-kapat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Disable-KaanOsTelemetry')) {
        Disable-KaanOsTelemetry @args
    }
}

function global:telemetri { telemetri-kapat @args }

# Oturum Anahtari Korumasi (Discord / Telegram Desktop / Session)
function global:token-koru {
    if ((Test-KaanProfileElevated -Command 'token-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanDiscordTokenProtector')) {
        Invoke-KaanDiscordTokenProtector @args
    }
}

function global:token-geri-al {
    if ((Test-KaanProfileElevated -Command 'token-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanDiscordTokenProtector')) {
        Undo-KaanDiscordTokenProtector @args
    }
}

function global:token-durum {
    [CmdletBinding()]
    param()
    # Salt okunur. SACL ve Guvenlik gunlugu yonetici ister; standart kabukta o alanlar
    # 'okunamadi' gorunur, komut yine calisir.
    if (-not (Import-KaanProfileFunction -Name 'Invoke-KaanDiscordTokenProtector')) { return }
    $status = Invoke-KaanDiscordTokenProtector -Status
    Write-Host ""
    Write-Host "  [OTURUM ANAHTARI KORUMASI]" -ForegroundColor DarkCyan
    if ([int]$status.TargetCount -eq 0) {
        Write-Host "   Discord, Telegram Desktop veya Session kurulu degil." -ForegroundColor DarkGray
        return
    }
    foreach ($folder in @($status.Folders)) {
        $izin = if ($folder.Hardened -eq $true) { 'daraltilmis' } elseif ($folder.Hardened -eq $false) { 'VARSAYILAN' } else { 'okunamadi' }
        $denetim = if ($folder.Audited -eq $true) { 'acik' } elseif ($folder.Audited -eq $false) { 'KAPALI' } else { 'okunamadi (yonetici gerekir)' }
        $renk = if ($folder.Hardened -eq $true -and $folder.Audited -eq $true) { 'Green' } else { 'Yellow' }
        Write-Host ("   * {0,-17}: izin {1}, okuma denetimi {2}" -f $folder.App, $izin, $denetim) -ForegroundColor $renk
    }
    $politika = if ($status.AuditPolicyOn -eq $true) { 'acik' } elseif ($status.AuditPolicyOn -eq $false) { 'KAPALI (okumalar kaydedilmez)' } else { 'okunamadi' }
    Write-Host ("   * Dosya sistemi denetimi: {0}" -f $politika) -ForegroundColor Gray
    if (-not $status.EventsRead) {
        Write-Host "   * Guvenlik gunlugu okunamadi (yonetici kabugu gerekir)." -ForegroundColor DarkGray
    } elseif ([int]$status.UnexpectedReadCount -eq 0) {
        Write-Host "   * Son 7 gunde istemci disi okuma yok." -ForegroundColor Green
    } else {
        Write-Host ("   * Son 7 gunde {0} beklenmeyen okuma (olay 4663):" -f $status.UnexpectedReadCount) -ForegroundColor Red
        foreach ($read in @($status.UnexpectedReads)) {
            Write-Host ("     {0:yyyy-MM-dd HH:mm}  {1,-17} {2}" -f $read.Time, $read.App, $read.Process) -ForegroundColor Red
        }
    }
    Write-Host ""
}

# MMCSS 'Games' Profili (rekabetci oyun onceligi)
function global:mmcss-ayar {
    if ((Test-KaanProfileElevated -Command 'mmcss-ayar' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Set-KaanMmcssTuning')) {
        Set-KaanMmcssTuning @args
    }
}

function global:mmcss-sifirla {
    if ((Test-KaanProfileElevated -Command 'mmcss-sifirla' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanMmcssTuning')) {
        Restore-KaanMmcssTuning @args
    }
}

# Canli Guvenlik Paneli (konsol). GUI'deki Update-KaanSecurityHudPanel pencere ve arka plan
# runspace'i ister; burada ayni veri ayni fonksiyonlarla okunup konsola basilir. Salt okunur.
function global:guvenlik-hud {
    [CmdletBinding()]
    param()
    if (-not (Import-KaanProfileFunction -Name 'Get-KaanSecurityHudSnapshot')) { return }
    if (-not (Import-KaanProfileFunction -Name 'ConvertTo-KaanSecurityHudState')) { return }
    $state = ConvertTo-KaanSecurityHudState -Snapshot (Get-KaanSecurityHudSnapshot)
    $labels = @{ Sysmon = 'Sysmon'; Asr = 'ASR'; Canary = 'Canary'; Token = 'Oturum' }
    Write-Host ""
    Write-Host "  [CANLI GUVENLIK PANELI]" -ForegroundColor DarkCyan
    foreach ($badge in @($state.Badges)) {
        $mark = '[?]'
        $color = 'DarkGray'
        if ($badge.State -eq 'Ok') { $mark = '[+]'; $color = 'Green' }
        elseif ($badge.State -eq 'Bad') { $mark = '[X]'; $color = 'Red' }
        $label = if ($labels.ContainsKey([string]$badge.Key)) { $labels[[string]$badge.Key] } else { [string]$badge.Key }
        Write-Host ("   {0} {1,-7}: {2}" -f $mark, $label, $badge.Text) -ForegroundColor $color
        if ($badge.State -ne 'Ok' -and $badge.Tip) { Write-Host ("         {0}" -f $badge.Tip) -ForegroundColor DarkGray }
    }
    Write-Host ("   {0}" -f $state.SummaryText) -ForegroundColor Gray
    Write-Host ""
}

# ==============================================================================
#  KAANUTIL & KAANGUI: HIZLI BASLATICI KISAYOLLARI
# ==============================================================================
# KaanUtil klasoru: kaanutil baslaticisi ve Import-KaanProfileFunction ayni listeyi kullanir.
# Get-KaanProfileRoot bolum [7]'de (KaanUtil Lazy-Load Bridge) tanimlidir; burada tekrar tanimlama gerek yok.

function global:kaanutil {
    <#
    .SYNOPSIS
        KaanUtil baslaticisini veya TUI/GUI komutlarini dogrudan calistirir.
    #>
    # [Parameter] ozniteligi fonksiyonu zaten gelismis yapar; [CmdletBinding()] bunu yalniz acikca yazar
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Arguments
    )
    $targetDir = Get-KaanProfileRoot

    if (-not $targetDir) {
        Write-Host "  [HATA] KaanUtil calisma dizini bulunamadi." -ForegroundColor Red
        return
    }

    $startPs1 = Join-Path $targetDir "Start-KaanUtil.ps1"
    $cmdLauncher = Join-Path $targetDir "KaanUtil-Baslat.cmd"

    # Eger arguman verildiyse (orn: -Gui, -Terminal) dogrudan PowerShell baslaticisini kullan
    if ($Arguments -and $Arguments.Count -gt 0) {
        if (Test-Path -LiteralPath $startPs1) {
            & $startPs1 @Arguments
            return
        }
    } else {
        # Konsol TUI / Menü kipi
        if (Test-Path -LiteralPath $cmdLauncher) {
            & cmd.exe /c "`"$cmdLauncher`""
            return
        } elseif (Test-Path -LiteralPath $startPs1) {
            & $startPs1 -Gui
            return
        }
    }
    Write-Host "  [HATA] KaanUtil baslaticisi bulunamadi." -ForegroundColor Red
}

function global:kaangui { kaanutil -Gui }

#endregion

#region [8] Help & Banner Menu
# ==============================================================================
#  [8] HELP & BANNER MENU
#  yardim (kompakt / -Detayli / -Kategori) ve acilis satiri.
# ==============================================================================

# ==============================================================================
#  YARDIM MENUSU
# ==============================================================================

function global:yardim {
    [CmdletBinding()]
    param(
        [Alias("Hepsi", "All", "Full")]
        [switch]$Detayli,

        [ArgumentCompleter({
            param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
            @('sistem', 'surucu', 'ag', 'oyun', 'dpi', 'guvenlik', 'arac', 'terminal', 'json') | Where-Object { $_ -like "$wordToComplete*" }
        })]
        [string]$Kategori
    )

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   ARSENIK CLI - SISTEM & KOMUT KILAVUZU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $kat = if ($Kategori) { $Kategori.ToLowerInvariant().Trim() } else { "" }

    # [1] VARSAYILAN: SADELESTIRILMIS TERMINAL HUD (Ekran Kaydirmaz)
    if (-not $Detayli -and [string]::IsNullOrWhiteSpace($kat)) {
        Write-Host "  [YONETIM & SISTEM]" -ForegroundColor DarkCyan
        Write-Host "   * durum / guncelle / temizle : " -NoNewline -ForegroundColor Yellow; Write-Host "Sistem HUD, program guncelleme, kalinti temizligi" -ForegroundColor Gray
        Write-Host "   * admin / otokapat <dk>      : " -NoNewline -ForegroundColor Yellow; Write-Host "Yonetici terminali, zaman ayarli guvenli kapatma" -ForegroundColor Gray
        Write-Host "   * snapshot / rollback        : " -NoNewline -ForegroundColor Yellow; Write-Host "Sistem ayarlarini JSON yedekleme ve geri yukleme" -ForegroundColor Gray
        Write-Host "   * yukselt <komut> / kaantrace: " -NoNewline -ForegroundColor Yellow; Write-Host "Komutu yonetici penceresinde calistir, sessiz hata izi" -ForegroundColor Gray
        Write-Host "   * uptime / reload-profile    : " -NoNewline -ForegroundColor Yellow; Write-Host "Sistem, oturum ve terminal acik kalma suresi; profili tazele" -ForegroundColor Gray

        Write-Host "`n  [TERMINAL]" -ForegroundColor DarkCyan
        Write-Host "   * ll/la / which / grep / touch: " -NoNewline -ForegroundColor Yellow; Write-Host "Renkli listeleme, komut yolu, metin arama, dosya olustur" -ForegroundColor Gray

        Write-Host "`n  [SURUCU & DONANIM]" -ForegroundColor DarkCyan
        Write-Host "   * driverguncelle / drivermgr : " -NoNewline -ForegroundColor Yellow; Write-Host "Eksik surucu tarama ve onarim (-Install ile kurar)" -ForegroundColor Gray

        Write-Host "`n  [AG, HIZ & GIZLILIK]" -ForegroundColor DarkCyan
        Write-Host "   * speedtest / hiz-capraz     : " -NoNewline -ForegroundColor Yellow; Write-Host "Ookla CLI ve 5 motorlu capraz ag/bufferbloat testi" -ForegroundColor Gray
        Write-Host "   * pingzero / myip / dnsleak  : " -NoNewline -ForegroundColor Yellow; Write-Host "Oyun pingi (CS2/Valo), yerel + dis IP ve DNS sizinti testi" -ForegroundColor Gray
        Write-Host "   * flushdns / ports           : " -NoNewline -ForegroundColor Yellow; Write-Host "DNS onbellegini temizle, dinleyen portlar ve sahip islemler" -ForegroundColor Gray

        Write-Host "`n  [PERFORMANS & OYUN]" -ForegroundColor DarkCyan
        Write-Host "   * gameboost / oyun           : " -NoNewline -ForegroundColor Yellow; Write-Host "Yuksek Performans plani, Standby RAM, DNS (geri al: oyunmodu-kapat)" -ForegroundColor Gray
        Write-Host "   * msi-ayarla / gecikme-opt   : " -NoNewline -ForegroundColor Yellow; Write-Host "GPU/Ag MSI modu, Zero-Ping ve MMCSS optimizasyonu" -ForegroundColor Gray
        Write-Host "   * dpc-durum / vbs-durum      : " -NoNewline -ForegroundColor Yellow; Write-Host "DPC/ISR gecikmeleri, Timer cozunurlugu, VBS/HVCI HUD" -ForegroundColor Gray
        Write-Host "   * mmcss-ayar / mmcss-sifirla : " -NoNewline -ForegroundColor Yellow; Write-Host "MMCSS 'Games' oyun onceligi / Windows fabrika degerleri" -ForegroundColor Gray

        Write-Host "`n  [AG & DPI GIZLILIGI]" -ForegroundColor DarkCyan
        Write-Host "   * dpi-baslat / dpi-durdur    : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI sansur engeli asma (Discord/Roblox/ECH)" -ForegroundColor Gray
        Write-Host "   * dpi-durum / sansur-tara    : " -NoNewline -ForegroundColor Yellow; Write-Host "DPI servis durumu HUD ve engelleme erisim testi" -ForegroundColor Gray

        Write-Host "`n  [SIBER GUVENLIK & KORUMA]" -ForegroundColor DarkCyan
        Write-Host "   * stealer-tara / telemetri   : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord token/infostealer avcisi, telemetri kapatma" -ForegroundColor Gray
        Write-Host "   * portlar / betik-incele     : " -NoNewline -ForegroundColor Yellow; Write-Host "Acik dinleme portlari, PS1/BAT statik guvenlik analizi" -ForegroundColor Gray
        Write-Host "   * <ad>-koru / <ad>-geri-al   : " -NoNewline -ForegroundColor Yellow; Write-Host "ransom, lolbas, browser, canary, recall, token kalkanlari" -ForegroundColor Gray
        Write-Host "   * token-durum / guvenlik-hud : " -NoNewline -ForegroundColor Yellow; Write-Host "Oturum klasoru erisim denetimi, Sysmon/ASR/Canary paneli" -ForegroundColor Gray

        Write-Host "`n  [ARACLAR]" -ForegroundColor DarkCyan
        Write-Host "   * kaangui                     : " -NoNewline -ForegroundColor Yellow; Write-Host "KaanUtil Grafik Arayuzunu (WPF GUI) baslatir" -ForegroundColor Gray
        Write-Host "   * jsonmin / fastjson / jsonschema: " -NoNewline -ForegroundColor Yellow; Write-Host "JSON sikistir, sema cikar ve sorgula" -ForegroundColor Gray

        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""
        return
    }

    $showAll = $Detayli -or ($kat -in @('all', 'hepsi', 'full', 'tam'))

    # [2] YONETIM & SISTEM
    if ($showAll -or ($kat -in @('sistem', 'yonetim', 'system'))) {
        Write-Host "  [YONETIM & SISTEM]" -ForegroundColor DarkCyan
        Write-Host "   * durum           : " -NoNewline -ForegroundColor Yellow; Write-Host "Donanim, CPU, RAM ve disk dolulugu HUD ekrani" -ForegroundColor Gray
        Write-Host "   * guncelle        : " -NoNewline -ForegroundColor Yellow; Write-Host "Winget uzerinden tum programlari tek seferde gunceller (-Full: Tum Sistem)" -ForegroundColor Gray
        Write-Host "   * guncelle-full   : " -NoNewline -ForegroundColor Yellow; Write-Host "Onaysiz tam guncelleme (Winget + CLI + Surucu + Git)" -ForegroundColor Gray
        Write-Host "   * cliguncelle     : " -NoNewline -ForegroundColor Yellow; Write-Host "CLI araclarini gunceller (npm, pip, uv, gh, bun, scoop)" -ForegroundColor Gray
        Write-Host "   * sistem-saglik   : " -NoNewline -ForegroundColor Yellow; Write-Host "Disk, TPM, SecureBoot, VT-x, Win11 uyumluluk (-Deep|-Json)" -ForegroundColor Gray
        Write-Host "   * arsenik-doktor  : " -NoNewline -ForegroundColor Yellow; Write-Host "Profil sagligi ve CLI arac envanteri" -ForegroundColor Gray
        Write-Host "   * admin / sudo/su : " -NoNewline -ForegroundColor Yellow; Write-Host "Bulunulan dizinde Yonetici (Elevated) terminali acar" -ForegroundColor Gray
        Write-Host "   * temizle         : " -NoNewline -ForegroundColor Yellow; Write-Host "Eski Temp / CrashDump ve DNS onbellegi (-GeriDonusum: Cop Kutusu, -IncludePrefetch)" -ForegroundColor Gray
        Write-Host "   * otokapat <sure> : " -NoNewline -ForegroundColor Yellow; Write-Host "Zaman ayarli guvenli kapatma (Orn: 30 dk, 23:30 | Iptal: iptalkapat)" -ForegroundColor Gray
        Write-Host "   * reload-profile  : " -NoNewline -ForegroundColor Yellow; Write-Host "PowerShell profilini terminali kapatmadan yeniden yukler" -ForegroundColor Gray
        Write-Host "   * uptime          : " -NoNewline -ForegroundColor Yellow; Write-Host "Sistemin, Windows oturumunun ve bu terminalin acik kalma suresi" -ForegroundColor Gray
        Write-Host "   * snapshot        : " -NoNewline -ForegroundColor Yellow; Write-Host "Mevcut sistem ayarlarini JSON olarak yedekler (deterministik rollback)" -ForegroundColor Gray
        Write-Host "   * rollback        : " -NoNewline -ForegroundColor Yellow; Write-Host "En son snapshot'tan sistem ayarlarini geri yukler" -ForegroundColor Gray
        Write-Host "   * yukselt <komut> : " -NoNewline -ForegroundColor Yellow; Write-Host "Profil komutunu yeni yonetici penceresinde calistirir (Orn: yukselt mmcss-ayar)" -ForegroundColor Gray
        Write-Host "   * kaantrace       : " -NoNewline -ForegroundColor Yellow; Write-Host "Profilin sessizce kaydettigi hata ve uyari izini listeler" -ForegroundColor Gray
    }

    # [3] SURUCU & DONANIM
    if ($showAll -or ($kat -in @('surucu', 'donanim', 'driver', 'drivers'))) {
        Write-Host "`n  [SURUCU & DONANIM]" -ForegroundColor DarkCyan
        Write-Host "   * drivermanager   : " -NoNewline -ForegroundColor Yellow; Write-Host "Gelismis surucu yoneticisi (-Mode Menu/Scan/DryRun/Update/Repair/Report)" -ForegroundColor Gray
        Write-Host "   * driverguncelle  : " -NoNewline -ForegroundColor Yellow; Write-Host "Eksik suruculeri tarar, plan gosterir; -Install ile onarir (-Offline, -Advanced, -AutoReboot)" -ForegroundColor Gray
        Write-Host "   * driver-eksik    : " -NoNewline -ForegroundColor Yellow; Write-Host "Durumu 'OK' olmayan, eksik veya arizali PnP aygitlarini listeler" -ForegroundColor Gray
        Write-Host "   * driver-liste    : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows imzali tum donanim suruculerini surumleriyle listeler" -ForegroundColor Gray
    }

    # [4] PERFORMANS & OYUN
    if ($showAll -or ($kat -in @('oyun', 'performans', 'dpc', 'game', 'gaming'))) {
        Write-Host "`n  [PERFORMANS & OYUN]" -ForegroundColor DarkCyan
        Write-Host "   * speedtest       : " -NoNewline -ForegroundColor Yellow; Write-Host "Resmi Ookla Speedtest CLI ile direkt ve detayli ag hiz olcumu (speedtest-cli)" -ForegroundColor Gray
        Write-Host "   * hiz-capraz / hiz: " -NoNewline -ForegroundColor Yellow; Write-Host "Ookla + Cloudflare + Fast.com + PingZero + Waveform 5 motorlu capraz test (-Web)" -ForegroundColor Gray
        Write-Host "   * waveform        : " -NoNewline -ForegroundColor Yellow; Write-Host "Waveform Bufferbloat CLI testi (Yuklu gecikme ve A+ - F notu | -Web)" -ForegroundColor Gray
        Write-Host "   * bufferbloat     : " -NoNewline -ForegroundColor Yellow; Write-Host "Bufferbloat olcumu (Waveform CLI; -Cross: Cloudflare hiz + yuk altinda gecikme)" -ForegroundColor Gray
        Write-Host "   * tracerate       : " -NoNewline -ForegroundColor Yellow; Write-Host "Python/Rich ag ve bufferbloat tanisi (kurulum: tracerate -Install | trace-rate)" -ForegroundColor Gray
        Write-Host "   * pongspeedtest   : " -NoNewline -ForegroundColor Yellow; Write-Host "Canli oyun sunucu roundtrip gecikme (pingzero alias)" -ForegroundColor Gray
        Write-Host "   * fast            : " -NoNewline -ForegroundColor Yellow; Write-Host "Fast.com (Netflix CDN) video akis hizi ve ISS bant daraltma testi" -ForegroundColor Gray
        Write-Host "   * pingzero        : " -NoNewline -ForegroundColor Yellow; Write-Host "CS2, Valorant, Blizzard, Cloudflare ve Google canli oyun ping/jitter testi" -ForegroundColor Gray
        Write-Host "   * gameboost / oyun: " -NoNewline -ForegroundColor Yellow; Write-Host "Yuksek Performans plani + Standby RAM + DNS; geri al: oyunmodu-kapat" -ForegroundColor Gray
        Write-Host "   * ramtemizle / ram: " -NoNewline -ForegroundColor Yellow; Write-Host "Bekleme (Standby) listesini bosaltir - yonetici (yukselt ramtemizle)" -ForegroundColor Gray
        Write-Host "   * vbs-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "VBS / HVCI (Bellek Butunlugu) durumu ve DPC gecikme etkisi" -ForegroundColor Gray
        Write-Host "   * qos-oyun        : " -NoNewline -ForegroundColor Yellow; Write-Host "DSCP 46 oyun paket onceliklendirme (CS2, Valorant, Apex)" -ForegroundColor Gray
        Write-Host "   * dpc-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "DPC/ISR gecikmeleri, Timer Cozunurlugu ve Donanim Metrikleri (latencymon)" -ForegroundColor Gray
        Write-Host "   * msi-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "Ekran karti ve Ag donanimi MSI (Message Signaled Interrupts) modu" -ForegroundColor Gray
        Write-Host "   * msi-ayarla      : " -NoNewline -ForegroundColor Yellow; Write-Host "GPU, ag karti ve USB aygitlarinda MSI modunu ve yuksek onceligi acar" -ForegroundColor Gray
        Write-Host "   * msi-geri-al     : " -NoNewline -ForegroundColor Yellow; Write-Host "MSI modu ayarlarini onceki durumuna geri dondurur" -ForegroundColor Gray
        Write-Host "   * gecikme-optimize: " -NoNewline -ForegroundColor Yellow; Write-Host "Zero-Ping, MMCSS, TCP ve NIC donanim gecikme optimizasyonunu uygular" -ForegroundColor Gray
        Write-Host "   * gecikme-geri-al : " -NoNewline -ForegroundColor Yellow; Write-Host "Donanim gecikme ve MMCSS ayarlarini orijinal durumuna dondurur" -ForegroundColor Gray
        Write-Host "   * mmcss-ayar      : " -NoNewline -ForegroundColor Yellow; Write-Host "MMCSS 'Games' profili: Priority 6, Scheduling/SFIO High (CS2, Valorant)" -ForegroundColor Gray
        Write-Host "   * mmcss-sifirla   : " -NoNewline -ForegroundColor Yellow; Write-Host "MMCSS 'Games' profilini Windows fabrika degerlerine dondurur" -ForegroundColor Gray
    }

    # [5] AG & DPI GIZLILIGI
    if ($showAll -or ($kat -in @('ag', 'dpi', 'sansur', 'vpn', 'net', 'network'))) {
        Write-Host "`n  [AG & DPI GIZLILIGI]" -ForegroundColor DarkCyan
        Write-Host "   * dpi-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI servisi, WinDivert surucusu ve aktif profil HUD" -ForegroundColor Gray
        Write-Host "   * sansur-tara     : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord, Roblox, Pastebin, Cloudflare ECH engelleme testi (dpi-tara)" -ForegroundColor Gray
        Write-Host "   * dpi-baslat      : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI baslatir (Orn: dpi-baslat TurkiyeGenel | TurkNetTtl4)" -ForegroundColor Gray
        Write-Host "   * dpi-durdur      : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI ve WinDivert surucusunu guvenli sekilde durdurur" -ForegroundColor Gray
        Write-Host "   * vpn-guard-baslat: " -NoNewline -ForegroundColor Yellow; Write-Host "VPN tuneli acildiginda GoodbyeDPI'yi bekleten nobetci servisi kurar" -ForegroundColor Gray
        Write-Host "   * vpn-guard-kapat : " -NoNewline -ForegroundColor Yellow; Write-Host "VPN Guard gorevini ve izleyici servisini kaldirir" -ForegroundColor Gray
        Write-Host "   * dnsleak         : " -NoNewline -ForegroundColor Yellow; Write-Host "DNS sizinti denetimi ve recursor sunucu tespiti" -ForegroundColor Gray
        Write-Host "   * nextdns-durum   : " -NoNewline -ForegroundColor Yellow; Write-Host "Canli NextDNS DoH/DoT, CLI ve kasa durumu (-Json)" -ForegroundColor Gray
        Write-Host "   * myip / benim-ip : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel bagdastirici IP'leri ile dis IP, sehir ve ISS bilgisi" -ForegroundColor Gray
        Write-Host "   * flushdns        : " -NoNewline -ForegroundColor Yellow; Write-Host "DNS onbellegini temizler (dns-temizle)" -ForegroundColor Gray
        Write-Host "   * ports           : " -NoNewline -ForegroundColor Yellow; Write-Host "Dinleyen TCP portlari, adresleri ve sahip islemler (acik-portlar, portlar)" -ForegroundColor Gray
    }

    # [6] SIBER GUVENLIK & KORUMA
    if ($showAll -or ($kat -in @('guvenlik', 'koruma', 'security', 'sec'))) {
        Write-Host "`n  [SIBER GUVENLIK & KORUMA]" -ForegroundColor DarkCyan
        Write-Host "   * stealer-tara    : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord token grabber, supheli autorun ve zararli avcisi" -ForegroundColor Gray
        Write-Host "   * stealer-tara-v2 : " -NoNewline -ForegroundColor Yellow; Write-Host "Gelismis infostealer avcisi (tarayici eklentileri, DLL sideload, gorevler)" -ForegroundColor Gray
        Write-Host "   * ransom-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "Fidye yazilimi (Ransomware) dosya uzantisi ve vssadmin kalkanini acar" -ForegroundColor Gray
        Write-Host "   * ransom-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Ransomware CFA ve Defender koruma ayarlarini geri alir" -ForegroundColor Gray
        Write-Host "   * lolbas-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "LOLBAS ve Windows Script Host (.vbs / .js) calistirmasini engeller" -ForegroundColor Gray
        Write-Host "   * lolbas-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows Script Host calistirma ayarlarini varsayilana dondurur" -ForegroundColor Gray
        Write-Host "   * browser-koru    : " -NoNewline -ForegroundColor Yellow; Write-Host "Tarayici oturum ve cerezlerini stealer erisimine karsi kilitler" -ForegroundColor Gray
        Write-Host "   * browser-geri-al : " -NoNewline -ForegroundColor Yellow; Write-Host "Tarayici App-Bound ve oturum sertlestirme ilkelerini geri alir" -ForegroundColor Gray
        Write-Host "   * canary-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "Bal kupu tuzak dosyalarini (honeypot) yerlestirir ve denetim acar" -ForegroundColor Gray
        Write-Host "   * canary-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Bal kupu tuzak dosyalarini kaldirir ve denetim politikasini dondurur" -ForegroundColor Gray
        Write-Host "   * recall-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows 11 24H2 Recall anlik goruntu ve AI ekran analizini kapatir" -ForegroundColor Gray
        Write-Host "   * recall-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Recall ve AI ekran analizi ayarlarini orijinal durumuna dondurur" -ForegroundColor Gray
        Write-Host "   * sysmon-durum    : " -NoNewline -ForegroundColor Yellow; Write-Host "Microsoft Sysmon gelismis tehdit izleme servis durumu" -ForegroundColor Gray
        Write-Host "   * telemetri-kapat : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows OS telemetrisi, DiagTrack ve reklam kimligini kapatir" -ForegroundColor Gray
        Write-Host "   * betik-incele <f>: " -NoNewline -ForegroundColor Yellow; Write-Host "Calistirmadan once betikleri (.ps1, .bat) guvenlik analizinden gecirir" -ForegroundColor Gray
        Write-Host "   * portlar         : " -NoNewline -ForegroundColor Yellow; Write-Host "Acik dinleme portlari ve islemleri (Sonlandir: killport <port>)" -ForegroundColor Gray
        Write-Host "   * token-koru      : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord/Telegram/Session oturum klasoru izinlerini daraltir, okumalari denetler" -ForegroundColor Gray
        Write-Host "   * token-geri-al   : " -NoNewline -ForegroundColor Yellow; Write-Host "Oturum klasoru izinlerini ve denetim ayarini yedekten geri yukler" -ForegroundColor Gray
        Write-Host "   * token-durum     : " -NoNewline -ForegroundColor Yellow; Write-Host "Koruma durumu ve son 7 gundeki istemci disi okumalar (olay 4663)" -ForegroundColor Gray
        Write-Host "   * guvenlik-hud    : " -NoNewline -ForegroundColor Yellow; Write-Host "Sysmon, ASR, Canary ve oturum anahtari kalkanlarinin canli durumu" -ForegroundColor Gray
    }

    # [7] ARACLAR
    if ($showAll -or ($kat -in @('arac', 'araclar', 'tools'))) {
        Write-Host "`n  [ARACLAR]" -ForegroundColor DarkCyan
        Write-Host "   * kaangui         : " -NoNewline -ForegroundColor Yellow; Write-Host "KaanUtil Grafik Arayuzunu (WPF GUI) baslatir" -ForegroundColor Gray
    }

    # [8] TERMINAL & UNIX ALISKANLIKLARI
    if ($showAll -or ($kat -in @('terminal', 'unix', 'linux', 'kabuk'))) {
        Write-Host "`n  [TERMINAL & UNIX ALISKANLIKLARI]" -ForegroundColor DarkCyan
        Write-Host "   * ll / la         : " -NoNewline -ForegroundColor Yellow; Write-Host "Renkli ayrintili listeleme (oznitelik, tarih, boyut); la gizli ogeleri de gosterir" -ForegroundColor Gray
        Write-Host "   * which <komut>   : " -NoNewline -ForegroundColor Yellow; Write-Host "Komutun calistigi yer ve turu (-a: tum eslesmeler)" -ForegroundColor Gray
        Write-Host "   * grep <desen>    : " -NoNewline -ForegroundColor Yellow; Write-Host "Dosyalarda ya da boru hattinda metin arar (-i duyarsiz, -v ters, -r alt dizin, -F duz metin)" -ForegroundColor Gray
        Write-Host "   * touch <dosya>   : " -NoNewline -ForegroundColor Yellow; Write-Host "Dosya olusturur veya degistirilme zamanini simdi yapar" -ForegroundColor Gray
        Write-Host "   * Tab / Ctrl+Space: " -NoNewline -ForegroundColor Yellow; Write-Host "Menu tamamlama; Yukari/Asagi ok: yazilan onekle gecmiste arama; F2: tahmin gorunumu" -ForegroundColor Gray
    }
    # [9] FAST JSON ENGINE & PYTHON ARACLARI
    if ($showAll -or ($kat -in @('json', 'python', 'hiz', 'speed', 'araclar'))) {
        Write-Host "`n  [FAST JSON ENGINE & PYTHON]" -ForegroundColor DarkCyan
        Write-Host "   * jsonmin <file>  : " -NoNewline -ForegroundColor Yellow; Write-Host "JSON dosyasindaki bosluklari atar, tek satira sikistirir (minify)" -ForegroundColor Gray
        Write-Host "   * jsonschema <file>: " -NoNewline -ForegroundColor Yellow; Write-Host "Buyuk JSON dosyasinin yalniz anahtar semasini (schema) cikarir" -ForegroundColor Gray
        Write-Host "   * fastjson <file> [sorgu]: " -NoNewline -ForegroundColor Yellow; Write-Host "jq ile hizli sorgu; jq yoksa orjson/json ile okunakli gosterir" -ForegroundColor Gray
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

# Karsilama: yalniz etkilesimli konsolda. Kurulu profil -Command / -File calistirmalarinda da yuklenir;
# orada bu satir betiklerin, zamanlanmis gorevlerin ve onlari okuyan araclarin ciktisina karisirdi.
# PSReadLine yalniz etkilesimli oturumda yuklu oldugu icin [2]'deki ayni denetim kullanilir.
if ($Host.Name -eq 'ConsoleHost' -and ('Microsoft.PowerShell.PSConsoleReadLine' -as [type])) {
    Write-Host "  [OK] arsenik Aktif! Komutlar icin: yardim" -ForegroundColor DarkCyan
}

#endregion
