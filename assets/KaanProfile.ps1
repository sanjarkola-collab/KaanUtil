# ==============================================================================
#  KAANUTIL MASTERPIECE POWERSHELL PROFILE (v4.4 PRO RESILIENT EDITION)
#  DOCTRINE: Low Ping | High FPS | Zero DNS Leaks | 5-Engine Speed | Zero-Port AI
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

# -- UTF-8 Kodlama & Konsol Guvencesi
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $global:OutputEncoding = [Console]::OutputEncoding
} catch { Write-KaanProfileTrace -Scope "Encoding" -Message "UTF-8 konsol kodlamasi ayarlanamadi: $($_.Exception.Message)" }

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
#  Guncelleme, surucu, otomatik kapatma, RAM / oyun modu, temizlik, durum, uptime, stealer avcisi, betik denetimi, admin / sudo / su / yukselt, winget otomatik guncelleme, FreeLLM.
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
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Id,
        [switch]$Silent,
        [switch]$IncludeUnknown,
        [switch]$Full,
        [switch]$DryRun
    )

    if ($Full) {
        Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   [GUNCELLE-FULL] Tum Ekosistem Bilesenleri Guncelleniyor" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan

        # 1. Windows Defender Imza Guncellemesi
        if (Get-Command Update-MpSignature -ErrorAction SilentlyContinue) {
            Write-Host "  -> Microsoft Defender antivirüs imzalari guncelleniyor..." -ForegroundColor Yellow
            if (-not $DryRun) {
                try { Update-MpSignature -ErrorAction SilentlyContinue; Write-Host "     [OK] Defender imzalari guncellendi." -ForegroundColor Green }
                catch { Write-Host "     [!] Defender guncellemesi atlandi: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 2. Scoop Paketleri
        $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($scoopCmd) {
            Write-Host "  -> Scoop paketleri taranip guncelleniyor..." -ForegroundColor Yellow
            if (-not $DryRun) {
                try { & $scoopCmd update *; Write-Host "     [OK] Scoop paketleri tamamlandi." -ForegroundColor Green }
                catch { Write-Host "     [!] Scoop guncellemesi basarisiz: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 3. Chocolatey Paketleri
        $chocoCmd = Get-Command choco.exe, choco -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($chocoCmd) {
            Write-Host "  -> Chocolatey paketleri taranip guncelleniyor..." -ForegroundColor Yellow
            if (-not $DryRun) {
                try { & $chocoCmd upgrade all -y; Write-Host "     [OK] Chocolatey paketleri tamamlandi." -ForegroundColor Green }
                catch { Write-Host "     [!] Chocolatey guncellemesi basarisiz: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }
    }

    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host "  [!] winget.exe bulunamadi. App Installer'i Microsoft Store'dan guncelleyin." -ForegroundColor Red
        return $false
    }
    $wingetExe = if (-not [string]::IsNullOrWhiteSpace([string]$winget.Source)) { [string]$winget.Source } else { [string]$winget.Name }

    Write-Host "`n  [GUNCELLE] Winget paketleri taranıyor..." -ForegroundColor Cyan
    $scanArgs = @('upgrade', '--locale', 'en-US')
    if ($IncludeUnknown) { $scanArgs += '--include-unknown' }

    $scanOutput = & $wingetExe @scanArgs 2>&1
    $lines = $scanOutput -split "`r?`n"
    $sepIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^-{20,}') { $sepIdx = $i; break }
    }

    $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
    if ($sepIdx -gt 0) {
        $header = $lines[$sepIdx - 1]
        $nameIdx = 0
        $idIdx = $header.IndexOf('Id')
        $verIdx = $header.IndexOf('Version')
        $availIdx = $header.IndexOf('Available')
        $srcIdx = $header.IndexOf('Source')

        $headerOk = ($idIdx -gt 0 -and $verIdx -gt $idIdx -and $availIdx -gt $verIdx)

        if ($headerOk) {
            for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '^\d+\s+upgrades available' -or $line -match '^\d+\s+package\(s\)') { break }
                if ($line.Length -gt $availIdx) {
                    $pName = $line.Substring(0, $idIdx).Trim()
                    $packageId = $line.Substring($idIdx, [math]::Min($verIdx - $idIdx, [math]::Max(0, $line.Length - $idIdx))).Trim()
                    $pVer = if ($line.Length -gt $verIdx) { $line.Substring($verIdx, [math]::Min($availIdx - $verIdx, [math]::Max(0, $line.Length - $verIdx))).Trim() } else { "" }
                    $pAvail = if ($srcIdx -gt 0 -and $line.Length -gt $srcIdx) {
                        $line.Substring($availIdx, [math]::Min($srcIdx - $availIdx, [math]::Max(0, $line.Length - $availIdx))).Trim()
                    } elseif ($line.Length -gt $availIdx) {
                        $line.Substring($availIdx).Trim()
                    } else { "" }

                    if (-not [string]::IsNullOrWhiteSpace($packageId)) {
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

    if ($packages.Count -eq 0) {
        Write-Host "  [OK] Guncellenecek yeni paket bulunamadi. Tum programlar guncel!" -ForegroundColor Green
        return $true
    }

    Write-Host ("  Bulunan guncellenebilir paket sayisi: {0}`n" -f $packages.Count) -ForegroundColor Yellow
    foreach ($p in $packages) {
        Write-Host ("   * {0,-35} [{1}] : {2} -> {3}" -f $(if ($p.Name.Length -gt 35) { $p.Name.Substring(0,32) + "..." } else { $p.Name }), $p.Id, $p.Current, $p.Available) -ForegroundColor Gray
    }
    Write-Host ""

    if ($DryRun) {
        Write-Host "  [DryRun] Tarama tamamlandi, kurulum yapilmadi." -ForegroundColor DarkYellow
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
        Oyunlarda ve AI modellerinde takilmalari onlemek icin atil Standby RAM bellegini bosaltir.
    #>
    [CmdletBinding()]
    param()
    Write-Host ""
    Write-Host "  * RAM Standby List ve Bellek Calisma Kumesi temizleniyor..." -ForegroundColor Yellow
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()

    if (-not ('KaanNativeMemHelper' -as [type])) {
        try {
            $csharpCode = 'using System; using System.Runtime.InteropServices; public class KaanNativeMemHelper { [DllImport("psapi.dll")] public static extern int EmptyWorkingSet(IntPtr hwProc); }'
            Add-Type -TypeDefinition $csharpCode -ErrorAction SilentlyContinue
        } catch { Write-KaanProfileTrace -Scope "MemPurge" -Message "psapi.dll EmptyWorkingSet arayuzu yuklenemedi: $($_.Exception.Message)" }
    }

    # Korumali sureclerde .Handle erisimi "Access is denied" firlatir; bu
    # BEKLENEN bir durumdur. 300+ surec icin ayri ayri iz birakmak halka
    # tamponunu tasirdigindan basarisizliklar sayilir ve dongu bitiminde
    # TEK satirda ozetlenir.
    $purged = 0
    $skipped = 0
    $memHelperLoaded = ('KaanNativeMemHelper' -as [type]) -ne $null
    if ($memHelperLoaded) {
        $excludedNames = @('System', 'Registry', 'smss', 'csrss', 'wininit', 'services', 'lsass', 'dwm', 'explorer')
        foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) {
            try {
                if ($proc.Id -gt 4 -and $proc.ProcessName -notin $excludedNames -and $proc.Handle -and -not $proc.HasExited) {
                    [void][KaanNativeMemHelper]::EmptyWorkingSet($proc.Handle)
                    $purged++
                }
            } catch {
                $skipped++
            }
        }
    }
    Write-KaanProfileTrace -Scope "MemPurge" -Message "Calisma seti temizligi: $purged surec islendi, $skipped atlandi (korumali/sonlanmis)."
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    if ($os) {
        Write-Host ("  [OK] Bellek Temizlendi! Guncel Bos RAM: {0} GB" -f [math]::Round($os.FreePhysicalMemory / 1MB, 2)) -ForegroundColor Green
    }
    Write-Host ""
}

function global:ram       { ramtemizle }

function global:gameboost {
    [CmdletBinding()]
    param()
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    Write-Host "   [GAMEBOOST] MAKSIMUM FPS & SIFIR GECIKME OYUN MODU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    ramtemizle
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    # Eskiden powercfg basarisiz olsa BILE "Guc Plani devrede" yaziliyordu.
    # Uretilmeyen bir etkiyi iddia etmek yasak: sonuc olculup oyle bildirilir.
    $global:LASTEXITCODE = 0
    powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c 2>$null
    $gucPlaniKod = $LASTEXITCODE
    $gucPlaniAd = "Ultimate Performance"
    if ($gucPlaniKod -ne 0) {
        $global:LASTEXITCODE = 0
        powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e 2>$null
        $gucPlaniKod = $LASTEXITCODE
        $gucPlaniAd = "Yuksek Performans"
    }
    Write-Host "  [OK] Standby RAM temizlendi." -ForegroundColor Green
    Write-Host "  [OK] DNS onbellegi sifirlandi." -ForegroundColor Green
    if ($gucPlaniKod -eq 0) {
        Write-Host ("  [OK] Guc plani devrede: {0}." -f $gucPlaniAd) -ForegroundColor Green
    } else {
        Write-Host ("  [!] Guc plani DEGISTIRILEMEDI (powercfg cikis kodu {0}); mevcut plan korundu." -f $gucPlaniKod) -ForegroundColor Yellow
    }
    Write-Host "  [OK] Sistem sifir gecikme oyun moduna hazir!" -ForegroundColor Cyan
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    Write-Host ""
}

function global:oyun     { gameboost }

function global:oyunmodu { gameboost }

# TEMIZLE: Temp, CrashDump, DNS ve Geri Donusum Kutusu Hizli Temizligi
function global:temizle {
    <#
    .SYNOPSIS
        Temp, CrashDump ve DNS onbellegini GUVENLI sekilde temizler.
    .DESCRIPTION
        Eski surum %TEMP% agacini yas filtresi ve izin listesi OLMADAN siliyordu.
        Bu, calisan yapay zeka / gelistirme araclarini (Antigravity, MCP sunuculari,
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
    #>
    [CmdletBinding()]
    param(
        [int]$MinAgeHours = 24,
        [switch]$IncludePrefetch
    )

    Write-Host ""
    Write-Host "  * Sistem gecici dosyalari ve onbellekler temizleniyor..." -ForegroundColor Cyan

    # Guvenilir arac kok dizinleri - SABIT KULLANICI ADI YOK, hepsi ortam
    # degiskenlerinden turetilir.
    $trustedRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Programs'),
        (Join-Path $env:LOCALAPPDATA 'Antigravity'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:APPDATA    'Code'),
        (Join-Path $env:APPDATA    'npm'),
        (Join-Path $env:USERPROFILE '.gemini'),
        (Join-Path $env:USERPROFILE '.claude'),
        (Join-Path $env:USERPROFILE '.hermes'),
        (Join-Path $env:USERPROFILE '.cache'),
        (Join-Path $env:USERPROFILE 'scoop'),
        'C:\MCP'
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

    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Clear-RecycleBin -Force -ErrorAction SilentlyContinue

    Write-Host ("  [OK] {0} oge silindi, {1} oge korundu (24 sa'ten yeni veya guvenilir arac dizini)." -f $silinen, $korunan) -ForegroundColor Green
    Write-Host "  [OK] DNS onbellegi ve Geri Donusum Kutusu temizlendi." -ForegroundColor Green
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

# [FREELLM] Tekil FreeLLM / Failover CLI
function global:freellm {
    <#
    .SYNOPSIS
        Tek komutla yerel FreeLLMAPI servisini yonetir veya sifir-port failover motoruna soru sorar.
    .DESCRIPTION
        Profilde iki ayri global:freellm tanimi olamaz: PowerShell son tanimi
        sessizce oncekini ezer. Bu tekil fonksiyon start/stop/open gibi servis
        komutlarini ve chat/models/health/status gibi sifir-port komutlarini
        ayni sozlesmede toplar.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Subcommand,

        [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs,

        [Parameter(ValueFromPipeline = $true)]
        [psobject]$InputObject
    )

    begin {
        $pipelineData = New-Object System.Collections.Generic.List[string]
    }
    process {
        if ($null -ne $InputObject) {
            $pipelineData.Add(($InputObject | Out-String).TrimEnd())
        }
    }
    end {
        $apiUrl = "http://localhost:3001"
    $appDir = $null
    $nodeCmd = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $nodePath = if ($nodeCmd) { $nodeCmd.Source } elseif (Test-Path 'C:\Program Files\nodejs\node.exe') { 'C:\Program Files\nodejs\node.exe' } else { 'node' }
    $mcpServer = $null
    # Once ortam degiskeni, sonra tasinabilir kullanici yollari, en sonda bu
    # makineye ozgu eski sabit yollar. Sabit surucu harfi TASINABILIR DEGILDIR;
    # baska bir makinede sessizce bulunamaz.
    $mcpCandidates = @()
    if ($env:KAAN_MCP_SERVER) { $mcpCandidates += $env:KAAN_MCP_SERVER }
    if ($env:KAAN_MCP_ROOT)   { $mcpCandidates += (Join-Path $env:KAAN_MCP_ROOT 'multi_provider_failover_mcp.js') }
    $mcpCandidates += @(
        (Join-Path $env:LOCALAPPDATA 'MCP\multi_provider_failover_mcp.js'),
        (Join-Path $env:USERPROFILE  '.mcp\multi_provider_failover_mcp.js'),
        'C:\MCP\multi_provider_failover_mcp.js',
        'D:\MCP\multi_provider_failover_mcp.js'
    )
    foreach ($c in $mcpCandidates) {
        if (Test-Path $c -PathType Leaf) { $mcpServer = $c; break }
    }
    if (-not $mcpServer) {
        $hermesCwd = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { $env:USERPROFILE }
        # "$hermesCwd\ MCP\..." icindeki BASTAKI BOSLUK bir yazim hatasiydi: boyle
        # bir dizin olusmaz, yani o aday HICBIR ZAMAN eslesemezdi.
        $fallbackPaths = @(
            (Join-Path $hermesCwd '.hermes\mcp\multi_provider_failover_mcp.js'),
            (Join-Path $hermesCwd 'MCP\multi_provider_failover_mcp.js')
        )
        foreach ($p in $fallbackPaths) {
            if (Test-Path $p -PathType Leaf) { $mcpServer = $p; break }
        }
    }
    if (-not $mcpServer) {
        Write-Verbose "[freellm] multi_provider_failover_mcp.js bulunamadi; MCP tabanli komutlar calismayi bilir."
    }

    # FreeLLMAPI yerel uygulama dizini coklu profil konumlarinda ara
    $appDirCandidates = @(
        (Join-Path ([Environment]::GetFolderPath('UserProfile')) ".gemini\antigravity\scratch\freellmapi"),
        (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "freellmapi"),
        (Join-Path ([Environment]::GetFolderPath('UserProfile')) ".freellmapi")
    )
    $appDirFound = $null
    foreach ($d in $appDirCandidates) {
        if (Test-Path $d -PathType Container) { $appDirFound = $d; break }
    }
    if ($appDirFound) { $appDir = $appDirFound }

    function Invoke-KaanFreeLlmJsonRpc {
        param([string]$ToolName, [hashtable]$Arguments = @{})
        if (-not $mcpServer -or -not (Test-Path -LiteralPath $mcpServer)) {
            Write-Host "  [!] multi_provider_failover_mcp.js bulunamadi. MCP sunucusu tanimli degil." -ForegroundColor Yellow
            return $null
        }
        $payload = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $ToolName; arguments = $Arguments } } | ConvertTo-Json -Depth 8 -Compress
        $global:LASTEXITCODE = 0
        $raw = & $nodePath -e @'
const { spawnSync } = require('node:child_process');
const payload = process.argv[1];
const server = process.argv[2];
const child = spawnSync('node', [server], { input: payload + '\n', encoding: 'utf8', timeout: 120000 });
if (child.error) { console.error(child.error.message); process.exit(1); }
if (child.status !== 0) { process.stderr.write(child.stderr || ''); process.exit(child.status || 1); }
const lines = (child.stdout || '').trim().split(/\r?\n/).filter(Boolean);
for (const line of lines) {
  const msg = JSON.parse(line);
  if (msg.id !== 1) continue;
  if (msg.error) { console.error(msg.error.message || JSON.stringify(msg.error)); process.exit(2); }
  const content = msg.result && msg.result.content && msg.result.content[0] ? msg.result.content[0].text : '';
  const meta = msg.result ? msg.result._meta : null;
  console.log(JSON.stringify({ content, meta }));
  process.exit(0);
}
process.exit(3);
'@ $payload $mcpServer
        if ($LASTEXITCODE -ne 0) { return $null }
        try { return ($raw | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
    }

    if (-not $Subcommand -and -not $RemainingArgs -and $pipelineData.Count -eq 0) { $Subcommand = 'help' }
    $query = if ($RemainingArgs) { ($RemainingArgs -join ' ').Trim() } else { '' }
    if ($Subcommand -and $Subcommand -notin @('start', 'stop', 'restart', 'open', 'models', 'health', 'status', 'help', 'chat', 'say')) {
        $query = if ($query) { "$Subcommand $query" } else { $Subcommand }
        $Subcommand = 'chat'
    }
    if ($pipelineData.Count -gt 0) {
        $pipedText = ($pipelineData -join "`n").Trim()
        $query = if ($query) { "$query`n`n--- [Dosya / Girdi Metni] ---`n$pipedText" } else { $pipedText }
        if ($Subcommand -notin @('start', 'stop', 'restart', 'open', 'models', 'health', 'status')) {
            $Subcommand = 'chat'
        }
    }

    switch ($Subcommand) {
        'start' {
            $existing = Get-NetTCPConnection -LocalPort 3001 -State Listen -ErrorAction SilentlyContinue
            if ($existing) { Write-Host "  [OK] FreeLLMAPI zaten calisiyor (Port 3001)." -ForegroundColor Green; return $true }
            if (-not (Test-Path $appDir)) { Write-Host "  [!] FreeLLMAPI dizini bulunamadi: $appDir" -ForegroundColor Red; return $false }
            Start-Process -FilePath $nodePath -ArgumentList "server/dist/index.js" -WorkingDirectory $appDir -WindowStyle Hidden
            Write-Host "  [OK] FreeLLMAPI arka planda baslatildi: $apiUrl" -ForegroundColor Green
            return $true
        }
        'stop' {
            # Yalniz dinleyen sunucu: -State olmadan 3001'i yerel (gecici) port olarak kullanan alakasiz
            # bir istemci baglantisinin sureci de zorla kapatilirdi
            $existing = Get-NetTCPConnection -LocalPort 3001 -State Listen -ErrorAction SilentlyContinue
            if ($existing) {
                $existing | ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }
                Write-Host "  [OK] FreeLLMAPI servisi durduruldu." -ForegroundColor Yellow
            } else {
                Write-Host "  FreeLLMAPI zaten calismiyor." -ForegroundColor DarkGray
            }
            return $true
        }
        'restart' { freellm stop | Out-Null; Start-Sleep -Seconds 1; return (freellm start) }
        'open' { Start-Process $apiUrl; return $true }
        'models' {
            Write-Host "`n  [FreeLLM] Ucretsiz model katalog ozeti:" -ForegroundColor Cyan
            if (Test-Path (Join-Path $appDir 'server\data\freeapi.db')) {
                & $nodePath -e @'
const { DatabaseSync } = require('node:sqlite');
const db = new DatabaseSync(process.argv[1]);
const rows = db.prepare('SELECT platform, model_id, display_name, intelligence_rank, context_window FROM models WHERE enabled=1 ORDER BY intelligence_rank ASC LIMIT 15').all();
for (const r of rows) console.log('  * [' + r.platform + '] ' + (r.display_name || r.model_id) + ' (Rank: ' + r.intelligence_rank + ', Context: ' + r.context_window + ')');
'@ (Join-Path $appDir 'server\data\freeapi.db')
            } else {
                Write-Host "  Katalog veritabani bulunamadi." -ForegroundColor Yellow
            }
            return $true
        }
        'health' {
            $res = Invoke-KaanFreeLlmJsonRpc -ToolName 'test_all_providers'
            if ($res) { Write-Host $res.content -ForegroundColor Cyan; return $true }
            return $false
        }
        'status' {
            $conn = Get-NetTCPConnection -LocalPort 3001 -State Listen -ErrorAction SilentlyContinue
            Write-Host ("`n  FreeLLMAPI servis durumu: {0}" -f $(if ($conn) { 'AKTIF (Port 3001)' } else { 'KAPALI' })) -ForegroundColor $(if ($conn) { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow })
            $res = Invoke-KaanFreeLlmJsonRpc -ToolName 'get_failover_status'
            if ($res) { Write-Host $res.content -ForegroundColor Cyan }
            return $true
        }
        { $_ -in @('chat', 'say') } {
            if ([string]::IsNullOrWhiteSpace($query)) { $query = Read-Host "  Soru / Prompt" }
            if ([string]::IsNullOrWhiteSpace($query)) { return $false }
            Write-Host "`n  [FreeLLM Yanitliyor...]`n" -ForegroundColor DarkCyan
            $res = Invoke-KaanFreeLlmJsonRpc -ToolName 'chat_completion' -Arguments @{ prompt = $query; provider = 'freellm' }
            if (-not $res -and -not [string]::IsNullOrWhiteSpace($env:OPENROUTER_API_KEY)) {
                Write-Host "  [OpenRouter API Fallback (openai/gpt-6-luna-pro)]..." -ForegroundColor Cyan
                try {
                    $body = @{
                        model = "openai/gpt-6-luna-pro"
                        messages = @(@{ role = "user"; content = $query })
                    } | ConvertTo-Json -Depth 5
                    $resp = Invoke-RestMethod -Uri "https://openrouter.ai/api/v1/chat/completions" `
                        -Method Post `
                        -Headers @{ "Authorization" = "Bearer $env:OPENROUTER_API_KEY"; "Content-Type" = "application/json" } `
                        -Body $body `
                        -TimeoutSec 30
                    if ($resp.choices -and $resp.choices[0].message) {
                        Write-Host $resp.choices[0].message.content -ForegroundColor Green
                        Write-Host ("`n--- [OpenRouter | Model: {0}] ---" -f $resp.model) -ForegroundColor DarkGray
                        return $true
                    }
                } catch {
                    Write-KaanProfileTrace -Scope "OpenRouterFallback" -Message "OpenRouter API hatasi: $($_.Exception.Message)"
                }
            }
            if (-not $res) { Write-Host "  [!] FreeLLM / OpenRouter istegi basarisiz." -ForegroundColor Red; return $false }
            Write-Host $res.content -ForegroundColor Green
            if ($res.meta) { Write-Host ("`n--- [{0} | Model: {1}{2}] ---" -f $res.meta.provider, $res.meta.model, $(if ($res.meta.cached) { ' | CACHED' } else { '' })) -ForegroundColor DarkGray }
            return $true
        }
        default {
            Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
            Write-Host "   FreeLLM / Failover CLI" -ForegroundColor White
            Write-Host "  ==========================================================================" -ForegroundColor Cyan
            Write-Host "   * freellm <soru>     : Tek seferlik soru sorar" -ForegroundColor Yellow
            Write-Host "   * freellm status     : Servis + failover durumunu gosterir" -ForegroundColor Yellow
            Write-Host "   * freellm models     : Ucretsiz model katalogunu listeler" -ForegroundColor Yellow
            Write-Host "   * freellm health     : Saglayici sagligini test eder" -ForegroundColor Yellow
            Write-Host "   * freellm start/stop : FreeLLMAPI port 3001 servisini yonetir" -ForegroundColor Yellow
            Write-Host "   * freellm open       : Dashboard'u acar" -ForegroundColor Yellow
            Write-Host "  ==========================================================================" -ForegroundColor Cyan
            return $true
        }
    }
    }
}

# Kisa ad; boru hatti girdisi de iletilir: Get-Content log.txt | ai ozetle
function global:ai { $input | freellm @args }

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
        } catch { }

        if (-not (Test-Path -LiteralPath $resolvedPath)) { return $false }

        # 2. Authenticode Dijital Imza Denetimi
        $sig = $null
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $resolvedPath -ErrorAction SilentlyContinue
        } catch { }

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
            $trustedHashes = @(
                'C73C4AC2A7CDC48829FE0F9D7EC91CA41C8B434490D4EB3205AAD69C7AA3B921', # v1.2.0.84 x64
                '2EAEAE1C0DDC5E5830E53F9FDB5437B1B1E383921E90E2D122F0EC2555EC2945', # v1.1.1 x64
                'CF2886E2024ED53C8D40BF6BF167576DA6CA2DCB2C793A602B73489BF3F7EF81'  # v1.0.0 x64
            )
            # Yalniz GERCEK winget paket kokunun altindaki Ookla kurulumu: yolun herhangi bir
            # yerinde eslesme 'C:\x\Microsoft\WinGet\Packages\Ookla.Speedtest.CLI_\speedtest.exe'
            # gibi taklit bir yolu da kabul ederdi. OrdinalIgnoreCase: tr-TR I/i katlamasi.
            $wingetRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages\Ookla.Speedtest.CLI_'
            $isWingetOokla = [System.IO.Path]::GetFullPath($resolvedPath).StartsWith($wingetRoot, [StringComparison]::OrdinalIgnoreCase)
            $currentHash = ''
            try {
                $currentHash = (Get-FileHash -LiteralPath $resolvedPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant()
            } catch { }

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
                try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$pending, $TimeoutMs + 2000) } catch { }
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

    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { }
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
                            } catch {}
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
                        } else { 0.0 }

                        $ooklaResult = [pscustomobject]@{
                            Status       = "Success"
                            Engine       = $dlEngine
                            Server       = "$($targetServer.sponsor) ($($targetServer.name))"
                            ISP          = $cIsp
                            PingMs       = $avgP
                            JitterMs     = $jitt
                            DownloadMbps = $dlMbps
                            UploadMbps   = 0.0
                        }
                    }
                } catch { }
            }

            if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
                Write-Host ("  | Sunucu    : {0} ({1})" -f $ooklaResult.Server, $ooklaResult.ISP) -ForegroundColor Green
                Write-Host ("  | Gecikme   : {0} ms (Jitter: +-{1} ms)" -f $ooklaResult.PingMs, $ooklaResult.JitterMs) -ForegroundColor Green
                Write-Host ("  | Indirme   : {0} Mbps  [{1} MB/s]" -f $ooklaResult.DownloadMbps, [math]::Round($ooklaResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
                if ($ooklaResult.UploadMbps -gt 0) {
                    Write-Host ("  | Yukleme   : {0} Mbps  [{1} MB/s]" -f $ooklaResult.UploadMbps, [math]::Round($ooklaResult.UploadMbps / 8, 2)) -ForegroundColor Magenta
                }
            }
        }

        # ----------------------------------------------------------------------
        # 2. CLOUDFLARE SPEEDTEST
        # ----------------------------------------------------------------------
        if ($runCloudflare -and $httpClient) {
            if ($runOokla) { Start-Sleep -Milliseconds 600 }
            Write-Host "`n  [2/5] CLOUDFLARE SPEEDTEST (speed.cloudflare.com - Omurga ve Peering)" -ForegroundColor DarkCyan

            try { $null = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult() } catch {}

            $cfUnloadedPings = [System.Collections.Generic.List[double]]::new()
            for ($i = 0; $i -lt 4; $i++) {
                $swU = [System.Diagnostics.Stopwatch]::StartNew()
                try {
                    $null = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                    $swU.Stop()
                    $cfUnloadedPings.Add([math]::Round($swU.Elapsed.TotalMilliseconds, 1))
                } catch { $swU.Stop() }
                Start-Sleep -Milliseconds 30
            }
            $cfBasePing = if ($cfUnloadedPings.Count -gt 0) { [math]::Round(($cfUnloadedPings | Measure-Object -Average).Average, 1) } else { 0.0 }
            $cfJitter = 0.0
            if ($cfUnloadedPings.Count -gt 1) {
                $cfDiffs = for ($cd = 1; $cd -lt $cfUnloadedPings.Count; $cd++) { [math]::Abs($cfUnloadedPings[$cd] - $cfUnloadedPings[$cd - 1]) }
                $cfJitter = [math]::Round(($cfDiffs | Measure-Object -Average).Average, 1)
            }

            Write-Host "  * Cloudflare Edge indirme ve yukleme akislari olculuyor..." -ForegroundColor Gray
            $cfDlSw = [System.Diagnostics.Stopwatch]::StartNew()
            $cfBytes = try { $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=20000000").GetAwaiter().GetResult().Length } catch { 0 }
            $cfDlSw.Stop()
            $cfDlMbps = if ($cfDlSw.Elapsed.TotalSeconds -gt 0 -and $cfBytes -gt 0) {
                [math]::Round((($cfBytes * 8) / 1000000) / $cfDlSw.Elapsed.TotalSeconds, 2)
            } else { 0.0 }

            $cfUlSw = [System.Diagnostics.Stopwatch]::StartNew()
            $cfUlSuccess = $false
            try {
                $uDummy = [byte[]]::new(3000000)
                (New-Object Random).NextBytes($uDummy)
                $uContent = [System.Net.Http.ByteArrayContent]::new($uDummy)
                try { $uResp = $httpClient.PostAsync("https://speed.cloudflare.com/__up", $uContent).GetAwaiter().GetResult() } finally { $uContent.Dispose() }
                $cfUlSw.Stop()
                if ($uResp.IsSuccessStatusCode) { $cfUlSuccess = $true }
            } catch { $cfUlSw.Stop() }
            $cfUlMbps = if ($cfUlSuccess -and $cfUlSw.Elapsed.TotalSeconds -gt 0) {
                [math]::Round(((3000000 * 8) / 1000000) / $cfUlSw.Elapsed.TotalSeconds, 2)
            } else { 0.0 }

            $cfResult = [pscustomobject]@{
                Status       = "Success"
                Engine       = "Cloudflare Edge"
                PingMs       = $cfBasePing
                JitterMs     = $cfJitter
                DownloadMbps = $cfDlMbps
                UploadMbps   = $cfUlMbps
            }

            Write-Host ("  | Edge Ping : {0} ms (Jitter: +-{1} ms)" -f $cfResult.PingMs, $cfResult.JitterMs) -ForegroundColor Green
            Write-Host ("  | Indirme   : {0} Mbps  [{1} MB/s]" -f $cfResult.DownloadMbps, [math]::Round($cfResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
            Write-Host ("  | Yukleme   : {0} Mbps  [{1} MB/s]" -f $cfResult.UploadMbps, [math]::Round($cfResult.UploadMbps / 8, 2)) -ForegroundColor Magenta
        }

        # ----------------------------------------------------------------------
        # 3. FAST.COM (Netflix Open Connect CDN)
        # ----------------------------------------------------------------------
        if ($runFast -and $httpClient) {
            if ($runOokla -or $runCloudflare) { Start-Sleep -Milliseconds 600 }
            Write-Host "`n  [3/5] FAST.COM (Netflix Open Connect CDN - Throttling Tespiti)" -ForegroundColor DarkCyan

            $fastToken = "YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm"
            try {
                $fHtml = $httpClient.GetStringAsync("https://fast.com").GetAwaiter().GetResult()
                if ($fHtml -match 'app-([a-zA-Z0-9]+)\.js') {
                    $jsCode = $httpClient.GetStringAsync("https://fast.com/$($matches[0])").GetAwaiter().GetResult()
                    if ($jsCode -match 'token:"([a-zA-Z0-9_-]+)"') { $fastToken = $matches[1] }
                }
            } catch { }

            $fastDlMbps = 0.0
            $fastServerName = "Netflix Open Connect (OCA)"
            try {
                $fastApiUrl = "https://api.fast.com/netflix/speedtest/v2?https=true&token=$fastToken&urlCount=2"
                $fastJson = $httpClient.GetStringAsync($fastApiUrl).GetAwaiter().GetResult()
                $targets = @(($fastJson | ConvertFrom-Json).targets)

                if ($targets -and $targets.Count -gt 0) {
                    $targetUrl = $targets[0].url
                    $tUri = [System.Uri]$targetUrl
                    $fastServerName = "Netflix OCA ($($tUri.Host))"

                    Write-Host "  * Netflix OCA dugumunden video akisi olculuyor..." -ForegroundColor Gray
                    # Warm the connection first: the Cloudflare baseline is measured on a warm one, and a
                    # fresh TLS handshake inside the timed window understated Fast.com on fast lines
                    try { $null = $httpClient.GetByteArrayAsync("$targetUrl&range=0-2047").GetAwaiter().GetResult() } catch { }
                    $fastSw = [System.Diagnostics.Stopwatch]::StartNew()
                    $fastData = $httpClient.GetByteArrayAsync("$targetUrl&range=0-20000000").GetAwaiter().GetResult()
                    $fastSw.Stop()
                    $fastBytes = $fastData.Length

                    if ($fastSw.Elapsed.TotalSeconds -gt 0 -and $fastBytes -gt 0) {
                        $fastDlMbps = [math]::Round((($fastBytes * 8) / 1000000) / $fastSw.Elapsed.TotalSeconds, 2)
                    }

                    # Fast.com is measured over one HTTP connection, so the ratio divides it by a speed
                    # measured the same way: Cloudflare's single-connection download. Ookla CLI uses
                    # parallel connections; single-connection throughput sits below it and a line with
                    # no throttling still showed a throttling warning. No such baseline: no ratio.
                    $throttleRatio = $null
                    $baseDl = if ($cfResult -and $cfResult.DownloadMbps -gt 0) { $cfResult.DownloadMbps } else { 0.0 }
                    if ($baseDl -gt 0) {
                        $throttleRatio = [math]::Round(($fastDlMbps / $baseDl) * 100, 1)
                        if ($throttleRatio -ge 75) {
                            $throttleStatus = "Kisitlama YOK (Tam Hiz - %$throttleRatio)"
                        } elseif ($throttleRatio -ge 50) {
                            $throttleStatus = "Hafif Peering Farki (%$throttleRatio)"
                        } else {
                            $throttleStatus = "UYARI: Video Throttling Tespiti! (%$throttleRatio)"
                        }
                    } else {
                        $throttleStatus = "Netflix CDN hizi: $fastDlMbps Mbps (karsilastirma icin tek baglantili olcum yok)"
                    }

                    $fastResult = [pscustomobject]@{
                        Status          = "Success"
                        Engine          = "Fast.com (Netflix CDN)"
                        Server          = $fastServerName
                        DownloadMbps    = $fastDlMbps
                        ThrottlingRatio = if ($null -ne $throttleRatio) { "%$throttleRatio" } else { "--" }
                        ThrottlingGrade = $throttleStatus
                    }

                    Write-Host ("  | OCA Dugu  : {0}" -f $fastResult.Server) -ForegroundColor Green
                    Write-Host ("  | Akis Hizi : {0} Mbps  [{1} MB/s]" -f $fastResult.DownloadMbps, [math]::Round($fastResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
                    # Green from the same 75% as the "Kisitlama YOK" verdict (it switched at 70)
                    Write-Host ("  | Throttling: {0}" -f $fastResult.ThrottlingGrade) -ForegroundColor $(if ($null -eq $throttleRatio) { "DarkGray" } elseif ($throttleRatio -ge 75) { "Green" } elseif ($throttleRatio -ge 50) { "Yellow" } else { "Red" })
                }
            } catch {
                Write-Host "  [!] Fast.com testi hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }

        # ----------------------------------------------------------------------
        # 4. PINGZERO (paralel gecikme, jitter ve kayip)
        # ----------------------------------------------------------------------
        if ($runPing) {
            Write-Host "`n  [4/5] PINGZERO (Paralel Gecikme, Jitter & Kayip Motoru)" -ForegroundColor DarkCyan
            $latencyTargets = [System.Collections.Generic.List[object]]::new()
            foreach ($gw in @(Get-KaanProfileDefaultGateway | Select-Object -First 1)) { $latencyTargets.Add([pscustomobject]@{ Name = "Ag Gecidi (yerel)"; Address = $gw; Local = $true }) }
            foreach ($t in @(
                @{ Name = "Cloudflare DNS";        Address = "1.1.1.1" },
                @{ Name = "Google DNS";            Address = "8.8.8.8" },
                @{ Name = "Quad9 DNS";             Address = "9.9.9.9" },
                @{ Name = "Riot Games TR (Ist.)";  Address = "104.160.143.212" },
                @{ Name = "Valve CS2 (Amsterdam)"; Address = "155.133.248.1" },
                @{ Name = "Valve CS2 (Frankfurt)"; Address = "155.133.226.1" }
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
        # 5. WAVEFORM BUFFERBLOAT TEST MOTORU (https://www.waveform.com/tools/bufferbloat)
        # ----------------------------------------------------------------------
        if ($runWaveform -and $httpClient) {
            Write-Host "`n  [5/5] WAVEFORM BUFFERBLOAT MOTORU (Yuk Altinda Gecikme Sondalari)" -ForegroundColor DarkCyan
            Write-Host "   Referans: https://www.waveform.com/tools/bufferbloat" -ForegroundColor DarkGray

            $probeClient = [System.Net.Http.HttpClient]::new()
            $probeClient.Timeout = [TimeSpan]::FromSeconds(4)
            $probeClient.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
            $probeClient.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")

            try {
                # 5A: Yüksüz Temel Gecikme (Unloaded Latency)
                Write-Host "  * Yuksuz temel gecikme (Unloaded Ping) olculuyor..." -ForegroundColor Gray
                $wfUnloadedList = [System.Collections.Generic.List[double]]::new()
                for ($w = 0; $w -lt 5; $w++) {
                    $sw = [System.Diagnostics.Stopwatch]::StartNew()
                    try {
                        $null = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                        $sw.Stop()
                        $wfUnloadedList.Add([math]::Round($sw.Elapsed.TotalMilliseconds, 1))
                    } catch { $sw.Stop() }
                    Start-Sleep -Milliseconds 30
                }
                $wfUnloadedPing = if ($wfUnloadedList.Count -gt 0) { [math]::Round(($wfUnloadedList | Measure-Object -Average).Average, 1) } else { 0.0 }
                $wfJitter = 0.0
                if ($wfUnloadedList.Count -gt 1) {
                    $diffs = for ($d = 1; $d -lt $wfUnloadedList.Count; $d++) { [math]::Abs($wfUnloadedList[$d] - $wfUnloadedList[$d - 1]) }
                    $wfJitter = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
                }

                # 5B: İndirme Doygunluğu ve Eşzamanlı Gecikme Sondaları (Download Bufferbloat)
                Write-Host "  * Indirme sirasinda aktif gecikme sondalari gonderiliyor..." -ForegroundColor Gray
                $wfDlSw = [System.Diagnostics.Stopwatch]::StartNew()
                $wfDlTask = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=25000000")
                $wfDlPings = [System.Collections.Generic.List[double]]::new()
                while (-not $wfDlTask.IsCompleted) {
                    $psw = [System.Diagnostics.Stopwatch]::StartNew()
                    try {
                        $null = $probeClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                        $psw.Stop()
                        $wfDlPings.Add([math]::Round($psw.Elapsed.TotalMilliseconds, 1))
                    } catch { $psw.Stop() }
                    Start-Sleep -Milliseconds 50
                }
                $wfDlSw.Stop()
                $wfDlBytes = try { $wfDlTask.GetAwaiter().GetResult().Length } catch { 0 }
                $wfDlMbps = if ($wfDlSw.Elapsed.TotalSeconds -gt 0 -and $wfDlBytes -gt 0) {
                    [math]::Round((($wfDlBytes * 8) / 1000000) / $wfDlSw.Elapsed.TotalSeconds, 2)
                } else { 0.0 }
                $wfDlLoadedPing = if ($wfDlPings.Count -gt 0) { [math]::Round(($wfDlPings | Measure-Object -Average).Average, 1) } else { $wfUnloadedPing }
                $wfDlDelta = [math]::Max(0.0, [math]::Round(($wfDlLoadedPing - $wfUnloadedPing), 1))

                # 5C: Yükleme Doygunluğu ve Eşzamanlı Gecikme Sondaları (Upload Bufferbloat)
                Write-Host "  * Yukleme sirasinda aktif gecikme sondalari gonderiliyor..." -ForegroundColor Gray
                $wfUlBytesArr = [byte[]]::new(4000000)
                (New-Object Random).NextBytes($wfUlBytesArr)
                $wfUlContent = [System.Net.Http.ByteArrayContent]::new($wfUlBytesArr)
                $wfUlSw = [System.Diagnostics.Stopwatch]::StartNew()
                $wfUlTask = $httpClient.PostAsync("https://speed.cloudflare.com/__up", $wfUlContent)
                $wfUlPings = [System.Collections.Generic.List[double]]::new()
                while (-not $wfUlTask.IsCompleted) {
                    $psw = [System.Diagnostics.Stopwatch]::StartNew()
                    try {
                        $null = $probeClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                        $psw.Stop()
                        $wfUlPings.Add([math]::Round($psw.Elapsed.TotalMilliseconds, 1))
                    } catch { $psw.Stop() }
                    Start-Sleep -Milliseconds 50
                }
                $wfUlSw.Stop()
                $null = try { $wfUlTask.GetAwaiter().GetResult() } catch { }
                if ($wfUlContent) { $wfUlContent.Dispose() }
                $wfUlMbps = if ($wfUlSw.Elapsed.TotalSeconds -gt 0) {
                    [math]::Round(((4000000 * 8) / 1000000) / $wfUlSw.Elapsed.TotalSeconds, 2)
                } else { 0.0 }
                $wfUlLoadedPing = if ($wfUlPings.Count -gt 0) { [math]::Round(($wfUlPings | Measure-Object -Average).Average, 1) } else { $wfUnloadedPing }
                $wfUlDelta = [math]::Max(0.0, [math]::Round(($wfUlLoadedPing - $wfUnloadedPing), 1))

                # 5D: Resmi Waveform Derecesi. A side with no ping back under load is not graded: its
                # loaded value fell back to the unloaded ping, the delta came out 0 and the grade an
                # invented A+.
                $wfDlMeasured = $wfDlPings.Count -gt 0
                $wfUlMeasured = $wfUlPings.Count -gt 0
                $measuredDeltas = @(if ($wfDlMeasured) { $wfDlDelta }; if ($wfUlMeasured) { $wfUlDelta })
                $maxDelta = if ($measuredDeltas.Count -gt 0) { ($measuredDeltas | Measure-Object -Maximum).Maximum } else { $null }
                $grade = if ($null -eq $maxDelta) { "Olculemedi" }
                         elseif ($maxDelta -le 5) { "A+" }
                         elseif ($maxDelta -le 30) { "A" }
                         elseif ($maxDelta -le 60) { "B" }
                         elseif ($maxDelta -le 100) { "C" }
                         elseif ($maxDelta -le 200) { "D" }
                         else { "F" }

                $gradeExp = switch ($grade) {
                    "Olculemedi" { "Yuk altinda gecikme sondasi donmedi; not verilemedi." }
                    "A+" { "Mukemmel - Sifir Bufferbloat. Oyun ve canli yayin icin ideal." }
                    "A"  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
                    "B"  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
                    "C"  { "Orta - Yuk altinda ping dalgalanmasi var." }
                    "D"  { "Zayif - Yuksek tampon birikmesi. Hat doluyken takilmalar olusur." }
                    "F"  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM onerilir." }
                }

                $gradeColor = switch ($grade) {
                    "Olculemedi" { [ConsoleColor]::DarkGray }
                    "A+" { [ConsoleColor]::Green }
                    "A"  { [ConsoleColor]::Green }
                    "B"  { [ConsoleColor]::Cyan }
                    "C"  { [ConsoleColor]::Yellow }
                    "D"  { [ConsoleColor]::DarkYellow }
                    "F"  { [ConsoleColor]::Red }
                }

                $waveformResult = [pscustomobject]@{
                    Status          = "Success"
                    Engine          = "Waveform Bufferbloat Engine"
                    Grade           = $grade
                    GradeText       = $gradeExp
                    UnloadedPingMs  = $wfUnloadedPing
                    DownloadDeltaMs = if ($wfDlMeasured) { "+$wfDlDelta ms" } else { "olculemedi" }
                    UploadDeltaMs   = if ($wfUlMeasured) { "+$wfUlDelta ms" } else { "olculemedi" }
                    DownloadMbps    = $wfDlMbps
                    UploadMbps      = $wfUlMbps
                }

                Write-Host ""
                Write-Host "  | Waveform Notu  : " -NoNewline -ForegroundColor Gray
                Write-Host ("[ {0} ] {1}" -f $grade, $gradeExp) -ForegroundColor $gradeColor
                Write-Host ("  | Temel Gecikme  : {0} ms (Jitter: +-{1} ms)" -f $wfUnloadedPing, $wfJitter) -ForegroundColor Gray
                Write-Host ("  | Indirme Farki  : {0}" -f $(if ($wfDlMeasured) { "$wfDlDelta ms (Yukte: $wfDlLoadedPing ms)" } else { "olculemedi" })) -ForegroundColor $(if (-not $wfDlMeasured) { "DarkGray" } elseif ($wfDlDelta -le 20) { "Green" } else { "Yellow" })
                Write-Host ("  | Yukleme Farki  : {0}" -f $(if ($wfUlMeasured) { "$wfUlDelta ms (Yukte: $wfUlLoadedPing ms)" } else { "olculemedi" })) -ForegroundColor $(if (-not $wfUlMeasured) { "DarkGray" } elseif ($wfUlDelta -le 20) { "Green" } else { "Yellow" })
                Write-Host ("  | Web Raporu     : https://www.waveform.com/tools/bufferbloat (waveform -Web)" -f $grade) -ForegroundColor DarkGray
            } finally {
                if ($probeClient) { $probeClient.Dispose() }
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

        if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
            Write-Host ("  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}" -f "1. Ookla Speedtest", "$($ooklaResult.PingMs) ms", "+-$($ooklaResult.JitterMs) ms", "$($ooklaResult.DownloadMbps) Mbps", $(if ($ooklaResult.UploadMbps -gt 0) { "$($ooklaResult.UploadMbps) Mbps" } else { "Tamamlandi" })) -ForegroundColor Green
        }
        if ($cfResult -and $cfResult.Status -eq "Success") {
            Write-Host ("  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}" -f "2. Cloudflare Edge", "$($cfResult.PingMs) ms", "+-$($cfResult.JitterMs) ms", "$($cfResult.DownloadMbps) Mbps", "$($cfResult.UploadMbps) Mbps") -ForegroundColor Cyan
        }
        if ($fastResult -and $fastResult.Status -eq "Success") {
            Write-Host ("  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}" -f "3. Fast.com (Netflix)", "OCA Akis", "--", "$($fastResult.DownloadMbps) Mbps", "Video CDN") -ForegroundColor Magenta
        }
        if ($pingResult -and $pingResult.Status -eq "Success") {
            Write-Host ("  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}" -f "4. PingZero (E-Spor)", "$($pingResult.BestPingMs) ms", "+-$($pingResult.JitterMs) ms", "--", "$($pingResult.GamingGrade)") -ForegroundColor Yellow
        }
        if ($waveformResult -and $waveformResult.Status -eq "Success") {
            Write-Host ("  {0,-20} {1,-12} {2,-12} {3,-15} {4,-15}" -f "5. Waveform Buffer", "$($waveformResult.UnloadedPingMs) ms", "--", "$($waveformResult.DownloadMbps) Mbps", "Grade: $($waveformResult.Grade)") -ForegroundColor Green
        }

        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [SENTEZ & HUCRESEL TESPITLER]" -ForegroundColor DarkCyan
        if ($ooklaResult) {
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
        Waveform'un resmi test metodolojisini terminale tasir:
        1. Yuksuz Temel Gecikme & Jitter (Unloaded Latency & Jitter)
        2. Indirme sirasinda aktif gecikme sondalari (Download Bufferbloat: +ms artisi)
        3. Yukleme sirasinda aktif gecikme sondalari (Upload Bufferbloat: +ms artisi)
        4. Resmi Waveform A+, A, B, C, D, F notlandirmasi ve oyun/konferans analizleri.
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

    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { }
    if (-not ('System.Net.Http.HttpClient' -as [type])) {
        Write-Host "  [HATA] System.Net.Http.HttpClient bulunamadi. PowerShell 5.1 veya 7+ gereklidir." -ForegroundColor Red
        return
    }

    if (-not $Quiet) {
        Write-Host ""
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   WAVEFORM BUFFERBLOAT TESTI (CLI)" -ForegroundColor White
        Write-Host "   Referans: https://www.waveform.com/tools/bufferbloat" -ForegroundColor DarkCyan
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
    }

    $client = [System.Net.Http.HttpClient]::new()
    $client.Timeout = [TimeSpan]::FromSeconds(30)
    $client.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
    $client.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")

    $probeClient = [System.Net.Http.HttpClient]::new()
    $probeClient.Timeout = [TimeSpan]::FromSeconds(5)
    $probeClient.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
    $probeClient.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")

    try {
        # 1. Yuksuz Temel Gecikme (Unloaded Latency & Jitter)
        Write-Host "  [1/3] Yuksuz temel gecikme (Unloaded Ping) olculuyor..." -ForegroundColor Yellow
        try { $null = $client.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult() } catch { }

        $unloadedList = [System.Collections.Generic.List[double]]::new()
        for ($i = 0; $i -lt 5; $i++) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $client.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $sw.Stop()
                $unloadedList.Add([math]::Round($sw.Elapsed.TotalMilliseconds, 1))
            } catch { $sw.Stop() }
            Start-Sleep -Milliseconds 30
        }
        $unloadedPing = if ($unloadedList.Count -gt 0) { [math]::Round(($unloadedList | Measure-Object -Average).Average, 1) } else { 0.0 }
        $jitter = 0.0
        if ($unloadedList.Count -gt 1) {
            $diffs = for ($d = 1; $d -lt $unloadedList.Count; $d++) { [math]::Abs($unloadedList[$d] - $unloadedList[$d - 1]) }
            $jitter = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
        }
        Write-Host ("       Temel Ping: {0} ms  |  Jitter: +-{1} ms" -f $unloadedPing, $jitter) -ForegroundColor Gray

        # 2. Indirme Doygunlugu ve Aktif Gecikme Sondalari (Download Bufferbloat)
        Write-Host "`n  [2/3] Indirme testi ve yuk altinda gecikme olculuyor..." -ForegroundColor Yellow
        $dlSw = [System.Diagnostics.Stopwatch]::StartNew()
        $dlPayloadBytes = 25000000
        $dlTask = $client.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=$dlPayloadBytes")
        $dlPings = [System.Collections.Generic.List[double]]::new()
        while (-not $dlTask.IsCompleted) {
            $psw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $probeClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $psw.Stop()
                $dlPings.Add([math]::Round($psw.Elapsed.TotalMilliseconds, 1))
            } catch { $psw.Stop() }
            Start-Sleep -Milliseconds 50
        }
        $dlSw.Stop()
        $dlBytes = try { $dlTask.GetAwaiter().GetResult().Length } catch { 0 }
        $dlMbps = if ($dlSw.Elapsed.TotalSeconds -gt 0 -and $dlBytes -gt 0) {
            [math]::Round((($dlBytes * 8) / 1000000) / $dlSw.Elapsed.TotalSeconds, 2)
        } else { 0.0 }
        $dlLoadedPing = if ($dlPings.Count -gt 0) { [math]::Round(($dlPings | Measure-Object -Average).Average, 1) } else { $unloadedPing }
        $dlDelta = [math]::Max(0.0, [math]::Round(($dlLoadedPing - $unloadedPing), 1))
        Write-Host ("       Indirme Hizi: {0} Mbps  |  Aktif Ping: {1}" -f $dlMbps, $(if ($dlPings.Count -gt 0) { "$dlLoadedPing ms (+$dlDelta ms)" } else { "olculemedi" })) -ForegroundColor Gray

        # 3. Yukleme Doygunlugu ve Aktif Gecikme Sondalari (Upload Bufferbloat)
        Write-Host "`n  [3/3] Yukleme testi ve yuk altinda gecikme olculuyor..." -ForegroundColor Yellow
        $ulPayloadBytes = 4000000
        $uDummy = [byte[]]::new($ulPayloadBytes)
        (New-Object Random).NextBytes($uDummy)
        $uContent = [System.Net.Http.ByteArrayContent]::new($uDummy)
        $ulSw = [System.Diagnostics.Stopwatch]::StartNew()
        $ulTask = $client.PostAsync("https://speed.cloudflare.com/__up", $uContent)
        $ulPings = [System.Collections.Generic.List[double]]::new()
        while (-not $ulTask.IsCompleted) {
            $psw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $probeClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $psw.Stop()
                $ulPings.Add([math]::Round($psw.Elapsed.TotalMilliseconds, 1))
            } catch { $psw.Stop() }
            Start-Sleep -Milliseconds 50
        }
        $ulSw.Stop()
        $null = try { $ulTask.GetAwaiter().GetResult() } catch { }
        if ($uContent) { $uContent.Dispose() }
        $ulMbps = if ($ulSw.Elapsed.TotalSeconds -gt 0) {
            [math]::Round((($ulPayloadBytes * 8) / 1000000) / $ulSw.Elapsed.TotalSeconds, 2)
        } else { 0.0 }
        $ulLoadedPing = if ($ulPings.Count -gt 0) { [math]::Round(($ulPings | Measure-Object -Average).Average, 1) } else { $unloadedPing }
        $ulDelta = [math]::Max(0.0, [math]::Round(($ulLoadedPing - $unloadedPing), 1))
        Write-Host ("       Yukleme Hizi: {0} Mbps  |  Aktif Ping: {1}" -f $ulMbps, $(if ($ulPings.Count -gt 0) { "$ulLoadedPing ms (+$ulDelta ms)" } else { "olculemedi" })) -ForegroundColor Gray

        # 4. Waveform Notu ve Degerlendirmesi. A side with no ping back under load is not graded
        # (its loaded value fell back to the unloaded ping and the grade came out an invented A+).
        $dlMeasured = $dlPings.Count -gt 0
        $ulMeasured = $ulPings.Count -gt 0
        $measuredDeltas = @(if ($dlMeasured) { $dlDelta }; if ($ulMeasured) { $ulDelta })
        $maxDelta = if ($measuredDeltas.Count -gt 0) { ($measuredDeltas | Measure-Object -Maximum).Maximum } else { $null }
        $grade = if ($null -eq $maxDelta) { "Olculemedi" }
                 elseif ($maxDelta -le 5) { "A+" }
                 elseif ($maxDelta -le 30) { "A" }
                 elseif ($maxDelta -le 60) { "B" }
                 elseif ($maxDelta -le 100) { "C" }
                 elseif ($maxDelta -le 200) { "D" }
                 else { "F" }

        $gradeExplanation = switch ($grade) {
            "Olculemedi" { "Yuk altinda gecikme sondasi donmedi; not verilemedi." }
            "A+" { "Mukemmel - Sifir Bufferbloat. Oyun, yayin ve konferans icin ideal." }
            "A"  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
            "B"  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
            "C"  { "Orta - Yuk altinda ping dalgalanmasi var. Oyun sirasinda indirme yapilmamali." }
            "D"  { "Zayif - Yuksek tampon birikmesi. Hat yogunken takilmalar olusur." }
            "F"  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM (Cake/FQ-CoDel) onerilir." }
        }

        $gradeColor = switch ($grade) {
            "Olculemedi" { [ConsoleColor]::DarkGray }
            "A+" { [ConsoleColor]::Green }
            "A"  { [ConsoleColor]::Green }
            "B"  { [ConsoleColor]::Cyan }
            "C"  { [ConsoleColor]::Yellow }
            "D"  { [ConsoleColor]::DarkYellow }
            "F"  { [ConsoleColor]::Red }
        }

        Write-Host ""
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "   WAVEFORM BUFFERBLOAT DERECESI: " -NoNewline -ForegroundColor White
        Write-Host ("[ {0} ]" -f $grade) -ForegroundColor $gradeColor
        Write-Host ("   Durum: {0}" -f $gradeExplanation) -ForegroundColor Gray
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host ("   * Temel Gecikme (Unloaded) : {0} ms (Jitter: +-{1} ms)" -f $unloadedPing, $jitter) -ForegroundColor White
        Write-Host ("   * Indirmede Gecikme        : {0}" -f $(if ($dlMeasured) { "$dlLoadedPing ms (+$dlDelta ms artis)" } else { "olculemedi" })) -ForegroundColor $(if (-not $dlMeasured) { "DarkGray" } elseif ($dlDelta -le 15) { "Green" } elseif ($dlDelta -le 45) { "Yellow" } else { "Red" })
        Write-Host ("   * Yuklemede Gecikme        : {0}" -f $(if ($ulMeasured) { "$ulLoadedPing ms (+$ulDelta ms artis)" } else { "olculemedi" })) -ForegroundColor $(if (-not $ulMeasured) { "DarkGray" } elseif ($ulDelta -le 15) { "Green" } elseif ($ulDelta -le 45) { "Yellow" } else { "Red" })
        Write-Host ("   * Indirme Hizi             : {0} Mbps  [{1} MB/s]" -f $dlMbps, [math]::Round($dlMbps / 8, 2)) -ForegroundColor Cyan
        Write-Host ("   * Yukleme Hizi             : {0} Mbps  [{1} MB/s]" -f $ulMbps, [math]::Round($ulMbps / 8, 2)) -ForegroundColor Magenta
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "   [TAVSIYE] Web arayuzunde grafikli rapor icin: " -NoNewline -ForegroundColor DarkGray
        Write-Host "waveform -Web" -ForegroundColor Cyan
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""

        if ($Json) {
            return [pscustomobject]@{
                Grade                = $grade
                GradeExplanation     = $gradeExplanation
                UnloadedPingMs       = $unloadedPing
                JitterMs             = $jitter
                DownloadMbps         = $dlMbps
                DownloadLoadedPingMs = if ($dlMeasured) { $dlLoadedPing } else { $null }
                DownloadDeltaMs      = if ($dlMeasured) { $dlDelta } else { $null }
                UploadMbps           = $ulMbps
                UploadLoadedPingMs   = if ($ulMeasured) { $ulLoadedPing } else { $null }
                UploadDeltaMs        = if ($ulMeasured) { $ulDelta } else { $null }
                WebUrl               = "https://www.waveform.com/tools/bufferbloat"
                Timestamp            = (Get-Date).ToString("o")
            }
        }
    } finally {
        if ($probeClient) { $probeClient.Dispose() }
        if ($client) { $client.Dispose() }
    }
}

function global:waveform-cli  { waveform @args }

function global:waveform-test { waveform @args }

function global:bufferbloat {
    <#
    .SYNOPSIS
        Bufferbloat olcumunu calistirir (Waveform metodolojisi veya Cloudflare).
    #>
    [CmdletBinding()]
    param(
        [switch]$Cross,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )
    if ($Cross) {
        if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
            hiz-capraz -CloudflareOnly @RemainingArgs
        } else {
            hiz-capraz -CloudflareOnly
        }
    } else {
        if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
            waveform @RemainingArgs
        } else {
            waveform
        }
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
    #>
    [CmdletBinding()]
    param(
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
        if ($py) {
            Write-Host "  * tracerate bulunamadi; pip uzerinden kuruluyor..." -ForegroundColor Yellow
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
            } catch { }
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
        Resmi Ookla Speedtest CLI istemcisini dogrudan calistirir ve detayli ag verisi sunar.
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

    if (-not $speedtestExe) {
        Write-Host "  [!] Ookla Speedtest CLI bulunamadi. WinGet uzerinden kuruluyor..." -ForegroundColor Yellow
        try {
            winget install --id Ookla.Speedtest.CLI --exact --silent --accept-source-agreements --accept-package-agreements | Out-Null
            $cand = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe"
            if (Test-Path -LiteralPath $cand) { $speedtestExe = $cand }
        } catch { }
    }

    if ($speedtestExe -and (Test-Path -LiteralPath $speedtestExe) -and -not (Test-BinaryTrust -Path $speedtestExe -ExpectedPublisher "*Ookla*")) {
        Write-Host "  [HATA] Ookla Speedtest CLI imza dogrulamasini gecemedi: $speedtestExe" -ForegroundColor Red
        return
    }
    if ($speedtestExe -and (Test-Path -LiteralPath $speedtestExe)) {
        if ($CliArgs -and $CliArgs.Count -gt 0) {
            & $speedtestExe @CliArgs
        } else {
            & $speedtestExe --accept-license --accept-gdpr
        }
    } else {
        Write-Host "  [HATA] Ookla Speedtest CLI yuklenemedi. 'winget install --id Ookla.Speedtest.CLI --exact' ile kurabilirsiniz." -ForegroundColor Red
        Write-Host "  * Alternatif olarak 3 motorlu capraz testi calistirabilirsiniz: hiz-capraz" -ForegroundColor Cyan
    }
}

function global:speedtest-cli { speedtest @args }

function global:dnstest {
    <#
    .SYNOPSIS
        Mevcut sistem DNS'i ile NextDNS (DoH), Cloudflare (DoH), Google (DoH) ve AdGuard sunucularini test eder.
    #>
    [CmdletBinding()]
    param([string]$Domain = "google.com")

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   [DNSTEST] DNS & DOH COZUMLEME VE GECIKME TESTI ({0})" -f $Domain) -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $dohEndpoints = @(
        @{ Name = "Mevcut Sistem DNS"; Type = "System" }
        @{ Name = "NextDNS (23eaec DoH)"; Url = "https://dns.nextdns.io/23eaec/dns-query?name=$Domain&type=A" }
        @{ Name = "Cloudflare DoH"; Url = "https://cloudflare-dns.com/dns-query?name=$Domain&type=A" }
        @{ Name = "Google DoH"; Url = "https://dns.google/resolve?name=$Domain&type=A" }
        @{ Name = "AdGuard DoH"; Url = "https://dns.adguard-dns.com/dns-query?name=$Domain&type=A" }
    )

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
    } catch { }

    # 2. NextDNS Dogrudan Teshis & DoH Denetimi
    Write-Host "`n  * NextDNS DoH / Sifreli DNS durumu teshis ediliyor..." -ForegroundColor DarkGray
    $nextDnsInfo = $null
    try {
        $nextDnsInfo = Invoke-RestMethod -Uri "https://test.nextdns.io" -TimeoutSec 4 -ErrorAction Stop
    } catch {
        try {
            $resp = Invoke-WebRequest -Uri "https://test.nextdns.io" -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop; try { $html = if ($resp) { $resp.Content } else { "" } } finally { if ($resp -is [IDisposable]) { $resp.Dispose() } }
            if ($html -match 'https://([a-z0-9]+\.test\.nextdns\.io)/') {
                $nextDnsInfo = Invoke-RestMethod -Uri $Matches[0] -TimeoutSec 3 -ErrorAction Stop
            }
        } catch { }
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
    } catch { }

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
    } catch { }

    # Sonda 3: Hizli dnsleaktest.com (2 sn sessiz deneme)
    try {
        $testId = [System.Guid]::NewGuid().ToString("N")
        $body = @{ identifiers = @($testId) } | ConvertTo-Json -Compress
        $init = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/identifiers" -Method Post -Body $body -ContentType "application/json" -TimeoutSec 2 -ErrorAction Stop
        if ($init) {
            $null = [System.Net.Dns]::GetHostAddresses("$testId.test.dnsleaktest.com")
            $qBody = @{ queries = @($testId) } | ConvertTo-Json -Compress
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
                1..6 | ForEach-Object { try { $null = [System.Net.Dns]::GetHostAddresses("$($_).$bashId.bash.ws") } catch {} }
                Start-Sleep -Milliseconds 300
                $bashData = Invoke-RestMethod -Uri "https://bash.ws/dnsleak/test/${bashId}?json" -TimeoutSec 5
                foreach ($item in $bashData) {
                    if ($item.type -eq 'dns' -and $item.ip) { $uniqueIps.Add([string]$item.ip) | Out-Null }
                }
            }
        } catch { }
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
        @{ Server = "155.133.248.1";   Region = "Valve CS2 (Amsterdam Hub)" }
        @{ Server = "155.133.226.1";   Region = "Valve CS2 (Frankfurt Hub)" }
        @{ Server = "185.60.112.157";  Region = "Blizzard Battle.net (EU Hub)" }
        @{ Server = "1.1.1.1";         Region = "Cloudflare Edge (Anycast)" }
        @{ Server = "8.8.8.8";         Region = "Google Public DNS (Global)" }
    )

    Write-Host ("  {0,-38} {1,-14} {2}" -f "BOLGE / SUNUCU", "PING (MS)", "JITTER") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    foreach ($t in $targets) {
        $pings = New-Object System.Collections.Generic.List[double]
        $pingSender = [System.Net.NetworkInformation.Ping]::new()
        for ($i = 0; $i -lt 3; $i++) {
            try {
                $reply = $pingSender.Send($t.Server, 2000)
                if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                    $pings.Add([double]$reply.RoundtripTime)
                }
            } catch { }
        }
        $pingSender.Dispose()

        if ($pings.Count -gt 0) {
            $avg = [math]::Round(($pings | Measure-Object -Average).Average, 1)
            $diffs = for ($i = 1; $i -lt $pings.Count; $i++) { [math]::Abs($pings[$i] - $pings[$i - 1]) }
            $jitter = if ($diffs.Count -gt 0) { [math]::Round(($diffs | Measure-Object -Average).Average, 1) } else { 0.0 }

            $color = if ($avg -lt 35) { [ConsoleColor]::Green } elseif ($avg -lt 75) { [ConsoleColor]::Yellow } else { [ConsoleColor]::Red }
            Write-Host ("  {0,-38} {1,-14} +-{2} ms" -f $t.Region, "$avg ms", $jitter) -ForegroundColor $color
        } else {
            Write-Host ("  {0,-38} {1,-14}" -f $t.Region, "Zaman Asimi") -ForegroundColor DarkGray
        }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function global:oyunping { pingzero }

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

# YouTube Indirici (Indirilenler / Downloads klasorune kaydeder)
function global:ytd {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Url)
    $ytdlp = Get-Command yt-dlp.exe, yt-dlp -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ytdlp) {
        Write-Host "  [!] yt-dlp bulunamadi. Yuklemek icin: winget install yt-dlp" -ForegroundColor Red
        return
    }
    $dlDir = Join-Path $HOME "Downloads"
    if (-not (Test-Path $dlDir)) { New-Item -ItemType Directory -Path $dlDir -Force | Out-Null }
    Write-Host "  [YTD] Video indiriliyor: $Url" -ForegroundColor Cyan
    & $ytdlp.Source -P $dlDir -f "bestvideo+bestaudio/best" --merge-output-format mp4 $Url
}

function global:ytmp3 {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Url)
    $ytdlp = Get-Command yt-dlp.exe, yt-dlp -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ytdlp) {
        Write-Host "  [!] yt-dlp bulunamadi. Yuklemek icin: winget install yt-dlp" -ForegroundColor Red
        return
    }
    $dlDir = Join-Path $HOME "Downloads"
    if (-not (Test-Path $dlDir)) { New-Item -ItemType Directory -Path $dlDir -Force | Out-Null }
    Write-Host "  [YTMP3] Ses (MP3) cikariliyor: $Url" -ForegroundColor Cyan
    & $ytdlp.Source -P $dlDir -x --audio-format mp3 --audio-quality 0 $Url
}

#endregion

#region [6] Fast JSON Engine
# ==============================================================================
#  [6] FAST JSON ENGINE
#  jsonmin / jsonschema / fastjson (Python, jq) ve pyreap (onayli Python sureci temizligi).
# ==============================================================================

# ==============================================================================
#  FAST JSON ENGINE & PYTHON ARACLARI (jsonmin / jsonschema / fastjson / pyreap)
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

function global:pyreap {
    <#
    .SYNOPSIS
        Uzun suredir calisan Python sureclerini komut satirlariyla listeler ve onayla sonlandirir.
    .DESCRIPTION
        Bu oturumdaki (servis olarak calismayan) python.exe / pythonw.exe surecleri,
        -OlderThanMinutes dakikadan eskiyse aday olur. Sure tek basina bir surecin askida
        kaldigini gostermez: Jupyter, MCP sunuculari ve uzun egitim isleri de eskidir. Bu yuzden
        her aday komut satiriyla gosterilir ve sonlandirmadan once onay istenir.
        -Force onaysiz sonlandirir, -WhatIf yalniz listeler.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [int]$OlderThanMinutes = 20,
        [switch]$Force
    )
    if ($Force -and -not $PSBoundParameters.ContainsKey('Confirm')) { $ConfirmPreference = 'None' }

    $now = Get-Date
    $cutoff = $now.AddMinutes(-$OlderThanMinutes)
    $sessionId = (Get-Process -Id $PID).SessionId
    $candidates = @(Get-Process -Name python, pythonw -ErrorAction SilentlyContinue | Where-Object {
            # Yonetici olarak calisan bir surecin baslangic zamani okunamayabilir; o surec atlanir
            try { $_.SessionId -eq $sessionId -and $_.StartTime -lt $cutoff } catch { $false }
        })
    if ($candidates.Count -eq 0) {
        Write-Host "  [OK] $OlderThanMinutes dakikadan eski Python sureci yok." -ForegroundColor DarkGray
        return
    }

    # Komut satirlari yalniz okunur. -WhatIf altinda Windows PowerShell 5.1, CimCmdlets'i otomatik
    # yuklerken modulun her Set-Alias satiri icin "What if" basiyordu; okuma tercihten yalitilir.
    $commandLines = @{}
    & {
        $WhatIfPreference = $false
        Get-CimInstance -ClassName Win32_Process -Filter "Name = 'python.exe' OR Name = 'pythonw.exe'" -ErrorAction SilentlyContinue |
            ForEach-Object { $commandLines[[int]$_.ProcessId] = $_.CommandLine }
    }

    $stopped = 0
    foreach ($process in $candidates) {
        $commandLine = if ($commandLines[[int]$process.Id]) { $commandLines[[int]$process.Id] } else { $process.Path }
        $label = "PID {0} ({1:N0} dk): {2}" -f $process.Id, ($now - $process.StartTime).TotalMinutes, $commandLine
        if ($PSCmdlet.ShouldProcess($label, "Python surecini sonlandir")) {
            try {
                Stop-Process -Id $process.Id -Force -ErrorAction Stop
                $stopped++
                Write-Host "  [OK] Sonlandirildi: $label" -ForegroundColor Green
            } catch {
                Write-Warning "Sonlandirilamadi ($label): $($_.Exception.Message)"
            }
        }
    }
    Write-Host ("  {0}/{1} Python sureci sonlandirildi." -f $stopped, $candidates.Count) -ForegroundColor Cyan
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
    param([string]$Command, [object[]]$Arguments)
    if (@($Arguments | Where-Object { [string]::Equals([string]$_, '-DryRun', [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { return $true }
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { return $true }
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
        Write-Host "   * gameboost / oyun           : " -NoNewline -ForegroundColor Yellow; Write-Host "Standby RAM bosalt, DNS sifirla, Max FPS modu" -ForegroundColor Gray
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

        Write-Host "`n  [ARACLAR & YAPAY ZEKA]" -ForegroundColor DarkCyan
        Write-Host "   * freellm / ai <soru>        : " -NoNewline -ForegroundColor Yellow; Write-Host "Ucretsiz failover AI asistani (sifir port), kaangui ile GUI" -ForegroundColor Gray
        Write-Host "   * ytd / ytmp3 <link>         : " -NoNewline -ForegroundColor Yellow; Write-Host "En yuksek kalitede MP4 video ve MP3 ses indirici" -ForegroundColor Gray
        Write-Host "   * jsonmin / fastjson / pyreap: " -NoNewline -ForegroundColor Yellow; Write-Host "JSON sikistir ve sorgula, uzun suren Python sureclerini temizle" -ForegroundColor Gray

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
        Write-Host "   * admin / sudo/su : " -NoNewline -ForegroundColor Yellow; Write-Host "Bulunulan dizinde Yonetici (Elevated) terminali acar" -ForegroundColor Gray
        Write-Host "   * temizle         : " -NoNewline -ForegroundColor Yellow; Write-Host "Temp, Prefetch, CrashDump, DNS ve Cop Kutusu kalintilarini siler" -ForegroundColor Gray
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
        Write-Host "   * bufferbloat     : " -NoNewline -ForegroundColor Yellow; Write-Host "Bufferbloat olcumu (Waveform CLI veya -Cross ile Cloudflare)" -ForegroundColor Gray
        Write-Host "   * tracerate       : " -NoNewline -ForegroundColor Yellow; Write-Host "Python/Rich ag ve bufferbloat tanisi (DNS, jitter, edge routing | trace-rate)" -ForegroundColor Gray
        Write-Host "   * pongspeedtest   : " -NoNewline -ForegroundColor Yellow; Write-Host "Canli oyun sunucu roundtrip gecikme (pingzero alias)" -ForegroundColor Gray
        Write-Host "   * fast            : " -NoNewline -ForegroundColor Yellow; Write-Host "Fast.com (Netflix CDN) video akis hizi ve ISS bant daraltma testi" -ForegroundColor Gray
        Write-Host "   * pingzero        : " -NoNewline -ForegroundColor Yellow; Write-Host "CS2, Valorant, Blizzard, Cloudflare ve Google canli oyun ping/jitter testi" -ForegroundColor Gray
        Write-Host "   * gameboost / oyun: " -NoNewline -ForegroundColor Yellow; Write-Host "Standby RAM bosaltir, DNS sifirlar, Max FPS oyun modunu acar" -ForegroundColor Gray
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

    # [7] ARACLAR & YAPAY ZEKA
    if ($showAll -or ($kat -in @('arac', 'araclar', 'ai', 'tools'))) {
        Write-Host "`n  [ARACLAR & YAPAY ZEKA]" -ForegroundColor DarkCyan
        Write-Host "   * freellm / ai    : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel failover + OpenRouter (openai/gpt-6-luna-pro) AI asistani (ai <soru>)" -ForegroundColor Gray
        Write-Host "   * ytd <link>      : " -NoNewline -ForegroundColor Yellow; Write-Host "En yuksek kalitede MP4 video/ses indirici" -ForegroundColor Gray
        Write-Host "   * ytmp3 <link>    : " -NoNewline -ForegroundColor Yellow; Write-Host "Videoyu dogrudan en yuksek kaliteli MP3 olarak indirir" -ForegroundColor Gray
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
        Write-Host "   * pyreap [-Force] : " -NoNewline -ForegroundColor Yellow; Write-Host "Uzun suredir calisan Python sureclerini listeler, onayla sonlandirir (-WhatIf: yalniz liste)" -ForegroundColor Gray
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
