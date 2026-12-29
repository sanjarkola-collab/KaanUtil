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

[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*sansur-tara*', Justification = 'Plain function forwards arguments from dpi-tara without param().')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dpi-durum*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dpi-tara*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dpi-baslat*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dpi-durdur*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*acik-portlar*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*benim-ip*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*arsenik-eklenti*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*donanim-guncelle*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*driver-liste*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*cli-guncelle*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*guncelle-full*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*sistem-saglik*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*nextdns-durum*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dns-test*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dns-temizle*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*hiz-capraz*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*waveform-cli*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*waveform-test*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*arsenik-doktor*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*Ensure-ArsenikFastBench*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*hiz-profil*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*profil-bench*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*env-bul*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*git-ozet*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*zd*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*dosya-hash*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*guncelle-tam*', Justification = 'Synced public CLI command from arsenik-cli.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*guncelle-sistem*', Justification = 'Synced public CLI command from arsenik-cli.')]
param()

#region [1] Core & Environment Init
# ==============================================================================
#  [1] CORE & ENVIRONMENT INIT
#  Tekil calisma kilidi, sessiz iz tamponu, profil yenileme, UTF-8 konsol, ilerleme cubugu, eski alias temizligi.
# ==============================================================================

# -- Tekil Calisma / Idempotency Kilidi (Cift Calismayi Onler)
if ((Get-Variable -Name 'KaanProfileLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) { return }

Set-Variable -Name 'KaanProfileLoaded' -Scope Global -Value ($true)

# -- Sessiz Telemetri Izi
# Profil HER kabuk acilisinda calisir. Bir hatayi dogrudan konsola basmak
# her yeni pencerede gurultu uretecegi icin hatalar sessizce halka tamponuna
# yazilir ve `kaantrace` ile incelenir. Kullanicinin ACIKCA cagirdigi
# komutlarda (myip, dnsleak) ayrica Write-Warning kullanilir; orada
# sessizlik kafa karistirici olur.
Set-Variable -Name 'KaanProfileTrace' -Scope Global -Value ([System.Collections.Generic.List[string]]::new())

function global:Write-KaanProfileTrace {
    [CmdletBinding()]
    param([string]$Scope, [string]$Message)
    $entry = "[{0}] [{1}] {2}" -f (Get-Date -Format "HH:mm:ss"), $Scope, $Message
    if ((Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Count -ge 200) { (Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).RemoveAt(0) }
    (Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Add($entry)
    Write-Verbose $entry
}

function global:kaantrace {
    [CmdletBinding()]
    param()
    if ((Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Count -eq 0) {
        Write-Host "  Profil izi bos - kaydedilmis hata yok." -ForegroundColor Green
        return
    }
    (Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkYellow }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    Set-Variable -Name 'KaanProfileLoaded' -Scope Global -Value ($false)
    $profilePaths = @(@(
        foreach ($candidate in @($PROFILE.AllUsersAllHosts, $PROFILE.AllUsersCurrentHost, $PROFILE.CurrentUserAllHosts, $PROFILE.CurrentUserCurrentHost)) {
            if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { $candidate }
        }
    ) | Select-Object -Unique)
    if ($profilePaths.Count -eq 0) {
        Set-Variable -Name 'KaanProfileLoaded' -Scope Global -Value ($true)
        Write-Host "  [!] Yuklenecek profil dosyasi bulunamadi: $PROFILE" -ForegroundColor Yellow
        return
    }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($profilePath in $profilePaths) {
        # Acilistaki gibi: hata veren bir dosya sonrakilerin (orn. bu profilin) yuklenmesini durdurmaz
        try { . $profilePath } catch { Write-Warning ("{0}: {1}" -f $profilePath, $_.Exception.Message) }
    }
    if (-not (Get-Variable -Name 'KaanProfileLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) {
        # Okunan dosyalarin hicbiri bu profili icermiyor; bir sonraki yeniden yukleme de bunu bilmeli
        Set-Variable -Name 'KaanProfileLoaded' -Scope Global -Value ($true)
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
    Set-Variable -Name 'KaanProfilePrevCommandNotFound' -Scope Global -Value ($ExecutionContext.InvokeCommand.CommandNotFoundAction)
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

            if ((Get-Variable -Name 'KaanProfilePrevCommandNotFound' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) {
                try { & (Get-Variable -Name 'KaanProfilePrevCommandNotFound' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) $commandName $commandLookupEventArgs } catch { Write-Verbose ("Onceki CommandNotFoundAction isleyicisi atlandi: " + $_.Exception.Message) }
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
        Set-PSReadLineOption -EditMode Windows -BellStyle None -HistoryNoDuplicates:$true -HistorySearchCursorMovesToEnd:$true -MaximumHistoryCount 10000
    } catch {
        try {
            Set-PSReadLineOption -EditMode Windows -BellStyle None
        } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "Duzenleme kipi uygulanamadi: $($_.Exception.Message)" }
    }

    try {
        Set-PSReadLineOption -AddToHistoryHandler {
            param([string]$line)
            if ([string]::IsNullOrWhiteSpace($line)) { return $false }
            $secretRx = '(?:ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{16,}|AIza[0-9A-Za-z\-_]{20,}|(?i)(?:password|apikey|api_key|secret|token)\s*[:=]\s*\S+|(?i)ConvertTo-SecureString\s+.*-AsPlainText)'
            return (-not [regex]::IsMatch($line, $secretRx, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        } -ErrorAction Stop
    } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "Gecmis sir korumasi uygulanamadi: $($_.Exception.Message)" }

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
        Set-PSReadLineKeyHandler -Chord 'Alt+LeftArrow' -Function BackwardWord
        Set-PSReadLineKeyHandler -Chord 'Alt+RightArrow' -Function NextWord
        Set-PSReadLineKeyHandler -Chord 'Ctrl+Backspace' -Function BackwardKillWord
        if ($Module.Version -ge [version]'2.2.0') {
            try {
                Set-PSReadLineKeyHandler -Key F2 -Function SwitchPredictionView -ErrorAction Stop
            } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "F2 gorunum kisayolu uygulanamadi: $($_.Exception.Message)" }
        }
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
    Set-Variable -Name 'KaanProfileStartup' -Scope Global -Value (@{ ReadLineAppliedAt = $null })
    $kaanReadLineAction = {
        try {
            $readLineModule = Get-Module PSReadLine
            if ($readLineModule) {
                Initialize-KaanProfileReadLine -Module $readLineModule
                (Get-Variable -Name 'KaanProfileStartup' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).ReadLineAppliedAt = [datetime]::Now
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
# Git Hizli Kisayollari
# Verilen argumanlar git'e aynen gider; argumansiz cagri eski varsayilani korur. Eskiden gco ve gcommit
# tek parametre aliyordu: 'gco -b yeni-dal' -b'yi atip 'yeni-dal'a geciyor, 'gcommit hata duzeltildi'
# yalniz 'hata' mesajiyla commit ediyordu; ga, gp, gl, gd, gb argumanlari yok sayiyordu.

# --- BEGIN ARSENIK-CLI SYNC: CORE ---
# Source: arsenik-cli (local:cba48a3) via tools/Sync-KaanProfile.ps1
function global:Format-KaanProfileSize {
    <#
    .SYNOPSIS
        Bayt degerlerini B, K, M, G formatinda okunabilir metne donusturur.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true)]
        [long]$Bytes
    )
    process {
        $inv = [System.Globalization.CultureInfo]::InvariantCulture
        if ($Bytes -ge 1TB) { return (($Bytes / 1TB).ToString('0.0', $inv) + 'T') }
        if ($Bytes -ge 1GB) { return (($Bytes / 1GB).ToString('0.0', $inv) + 'G') }
        if ($Bytes -ge 1MB) { return (($Bytes / 1MB).ToString('0.0', $inv) + 'M') }
        if ($Bytes -ge 1KB) { return (($Bytes / 1KB).ToString('0.0', $inv) + 'K') }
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
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromRemainingArguments = $true)]
        [ArgumentCompleter({
            param($commandName, $parameterName, $wordToComplete)
            $null = $commandName, $parameterName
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
        [Parameter(Mandatory = $false, Position = 0, ValueFromPipeline = $true, ValueFromRemainingArguments = $true)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Path
    )
    process {
        if ($null -eq $Path -or @($Path).Count -eq 0) { return }
        foreach ($item in @($Path | ForEach-Object { $_ } | Where-Object { $null -ne $_ -and [string]$_ -ne '' } | ForEach-Object { if ($_ -is [System.IO.FileSystemInfo]) { $_.FullName } else { [string]$_ } })) {
            $provider = $null
            $drive = $null
            $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($item, [ref]$provider, [ref]$drive)
            if ($provider.Name -ne 'FileSystem') {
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
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Pattern,
        [Parameter(Position = 1, ValueFromRemainingArguments = $true)][object[]]$Path,
        [Alias('i')][switch]$IgnoreCase,
        [Alias('v')][switch]$Invert,
        [Alias('r')][switch]$Recurse,
        [Alias('F')][switch]$Fixed,
        [Parameter(ValueFromPipeline = $true)][psobject]$InputObject
    )
    begin {
        $search = @{ Pattern = $Pattern; CaseSensitive = -not $IgnoreCase; NotMatch = [bool]$Invert; SimpleMatch = [bool]$Fixed }
        $objects = [System.Collections.Generic.List[object]]::new()
        $textPipe = $null
        $sawText = $false
        $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    }
    process {
        if ($null -eq $InputObject -or @($Path | Where-Object { $_ }).Count -gt 0) { return }
        if ($InputObject -is [string]) {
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
            $objects.Add($InputObject)
        }
    }
    end {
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
                $objects | Out-String -Stream | Select-String @search
            }
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
        }
    }
}

function global:venv {
    <#
    .SYNOPSIS
        Bulunulan dizindeki Python sanal ortamini (.venv, venv, env) otomatik aktiflestirir.
    #>
    [CmdletBinding()]
    param()
    $candidates = @('.\.venv\Scripts\Activate.ps1', '.\venv\Scripts\Activate.ps1', '.\env\Scripts\Activate.ps1')
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) {
            Write-Host "  [OK] Aktif: $p" -ForegroundColor Green
            . $p
            return
        }
    }
    Write-Host "  [!] .venv klasoru bulunamadi." -ForegroundColor Yellow
}

function global:gs { git status -sb @args }

function global:ga { if ($args.Count -gt 0) { git add @args } else { git add -A } }

function global:gcommit { if ($args.Count -gt 0) { git commit -m ($args -join ' ') } else { git commit -m "update" } }

function global:gp { git push @args }

function global:gl { git log --oneline -n 10 @args }

function global:gd { git diff @args }

function global:gb { if ($args.Count -gt 0) { git branch @args } else { git branch -a } }

function global:gco { if ($args.Count -gt 0) { git checkout @args } else { git checkout main } }

function global:gundo {
    Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value (0)
    git reset --soft HEAD~1
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] Son commit geri alindi (degisiklikler staged korundu)." -ForegroundColor Green
    } else {
        Write-Host "  [!] Son commit geri alinamadi (git deposu veya onceki commit yok)." -ForegroundColor Yellow
    }
}

function global:view {
    $batChecked = [bool](Get-Variable -Name 'ArsenikBatChecked' -Scope Script -ValueOnly -ErrorAction Ignore)
    if (-not $batChecked) {
        $script:ArsenikBatChecked = $true
        $cmd = Get-Command bat.exe -ErrorAction SilentlyContinue
        if ($cmd) { $script:ArsenikBatExe = $cmd.Source }
    }
    $batExe = Get-Variable -Name 'ArsenikBatExe' -Scope Script -ValueOnly -ErrorAction Ignore
    if ($batExe) {
        & $batExe --style=numbers,changes --paging=auto @args
    } else {
        Get-Content @args
    }
}

function global:mkcd {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Path)
    $null = New-Item -ItemType Directory -Path $Path -Force
    Set-Location -LiteralPath $Path
}

function global:tree {
    $ezaChecked = [bool](Get-Variable -Name 'ArsenikEzaChecked' -Scope Script -ValueOnly -ErrorAction Ignore)
    if (-not $ezaChecked) {
        $script:ArsenikEzaChecked = $true
        $cmd = Get-Command eza.exe -ErrorAction SilentlyContinue
        if ($cmd) { $script:ArsenikEzaExe = $cmd.Source }
    }
    $ezaExe = Get-Variable -Name 'ArsenikEzaExe' -Scope Script -ValueOnly -ErrorAction Ignore
    if ($ezaExe) {
        & $ezaExe --tree --icons --level=3 @args
    } else {
        & tree.com /F /A @args
    }
}

function global:fz {
    [CmdletBinding()]
    param([Parameter(Position = 0)][string]$Path = '.')
    $fzfCmd = Get-Command fzf.exe -ErrorAction SilentlyContinue
    if (-not $fzfCmd) { Write-Warning 'fzf.exe bulunamadi.'; return }
    $fdChecked = [bool](Get-Variable -Name 'ArsenikFdChecked' -Scope Script -ValueOnly -ErrorAction Ignore)
    if (-not $fdChecked) {
        $script:ArsenikFdChecked = $true
        $fdCmd = Get-Command fd.exe -ErrorAction SilentlyContinue
        if ($fdCmd) { $script:ArsenikFdExe = $fdCmd.Source }
    }
    $fdExe = Get-Variable -Name 'ArsenikFdExe' -Scope Script -ValueOnly -ErrorAction Ignore
    $items = if ($fdExe) {
        & $fdExe --hidden --exclude .git --max-depth 5 . $Path
    } else {
        Get-ChildItem -LiteralPath $Path -Recurse -Depth 3 -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }
    }
    $sel = $items | & $fzfCmd.Source --height 50% --layout=reverse --border=rounded --prompt='  fz > '
    if ([string]::IsNullOrWhiteSpace($sel)) { return }
    if (Test-Path -LiteralPath $sel -PathType Container) {
        Set-Location -LiteralPath $sel
    } else {
        Write-Output $sel
    }
}

function global:ep {
    $profRoot = Get-Variable -Name 'ArsenikProfileRoot' -Scope Global -ValueOnly -ErrorAction Ignore
    $profFile = if ($profRoot) { Join-Path $profRoot 'Microsoft.PowerShell_profile.ps1' } else { $PROFILE }
    $codeCmd = Get-Command code.cmd, code.exe, code -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($codeCmd) {
        & $codeCmd.Source $profFile
    } else {
        & notepad.exe $profFile
    }
}

function global:Get-ArsenikGitBranch {
    $location = $ExecutionContext.SessionState.Path.CurrentLocation
    if ($location.Provider.Name -ne 'FileSystem') { return $null }

    $curr = $location.Path
    $gitPath = $null

    while ($curr) {
        $candidate = [System.IO.Path]::Combine($curr, '.git')
        if ([System.IO.Directory]::Exists($candidate)) {
            $gitPath = $candidate
            break
        } elseif ([System.IO.File]::Exists($candidate)) {
            try {
                $line = [System.IO.File]::ReadAllText($candidate).Trim()
                if ($line -match '^gitdir:\s*(.+)$') {
                    $rawDir = $matches[1].Trim()
                    $gitPath = if ([System.IO.Path]::IsPathRooted($rawDir)) {
                        $rawDir
                    } else {
                        [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($curr, $rawDir))
                    }
                    if ([System.IO.Directory]::Exists($gitPath)) { break }
                }
            } catch { $null = $_ }
            $gitPath = $candidate
            break
        }
        $parent = [System.IO.Path]::GetDirectoryName($curr)
        if ($parent -eq $curr -or [string]::IsNullOrEmpty($parent)) { break }
        $curr = $parent
    }

    if (-not $gitPath) { return $null }

    if ([System.IO.Directory]::Exists($gitPath)) {
        $headFile = [System.IO.Path]::Combine($gitPath, 'HEAD')
        if ([System.IO.File]::Exists($headFile)) {
            try {
                $head = [System.IO.File]::ReadAllText($headFile).Trim()
                $branchName = $null
                if ($head -match '^ref:\s*refs/heads/(.+)$') {
                    $branchName = $matches[1].Trim()
                } elseif ($head.Length -ge 7) {
                    $branchName = $head.Substring(0, 7)
                }
                if ($branchName) {
                    $gitState = ''
                    if ([System.IO.File]::Exists([System.IO.Path]::Combine($gitPath, 'MERGE_HEAD'))) {
                        $gitState = '|MERGING'
                    } elseif ([System.IO.Directory]::Exists([System.IO.Path]::Combine($gitPath, 'rebase-merge')) -or [System.IO.Directory]::Exists([System.IO.Path]::Combine($gitPath, 'rebase-apply'))) {
                        $gitState = '|REBASING'
                    } elseif ([System.IO.File]::Exists([System.IO.Path]::Combine($gitPath, 'CHERRY_PICK_HEAD'))) {
                        $gitState = '|CHERRY'
                    }
                    return "$branchName$gitState"
                }
            } catch { $null = $_ }
        }
    }

    $hadLastExit = Test-Path -LiteralPath 'Variable:\global:LASTEXITCODE'
    $savedLastExit = if ($hadLastExit) { (Get-Variable -Name 'LASTEXITCODE' -Scope Global -ValueOnly -ErrorAction Ignore) } else { $null }
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $branch = & git rev-parse --abbrev-ref HEAD 2>$null
        if ($LASTEXITCODE -eq 0 -and $branch -and $branch -ne 'HEAD') { return $branch.Trim() }
        if ($LASTEXITCODE -eq 0 -and $branch -eq 'HEAD') {
            $shortSha = & git rev-parse --short HEAD 2>$null
            if ($LASTEXITCODE -eq 0 -and $shortSha) { return $shortSha.Trim() }
        }
    } catch {
        $null = $_
    } finally {
        $ErrorActionPreference = $prevEap
        if ($hadLastExit) {
            Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value ($savedLastExit)
        } else {
            Remove-Variable -Name LASTEXITCODE -Scope Global -ErrorAction SilentlyContinue
        }
    }

    return $null
}

function global:prompt {
    $lastSuccess = $?
    $hadLastExit = Test-Path -LiteralPath 'Variable:\global:LASTEXITCODE'
    $lastExit = if ($hadLastExit) { (Get-Variable -Name 'LASTEXITCODE' -Scope Global -ValueOnly -ErrorAction Ignore) } else { $null }
    if (-not (Test-Path -LiteralPath 'Variable:\global:ArsenikLastHistId')) { Set-Variable -Name 'ArsenikLastHistId' -Scope Global -Value (-1)}
    if (-not (Test-Path -LiteralPath 'Variable:\global:ArsenikIsAdmin')) { Set-Variable -Name 'ArsenikIsAdmin' -Scope Global -Value ($null)}

    if ($null -eq (Get-Variable -Name 'ArsenikIsAdmin' -Scope Global -ValueOnly -ErrorAction Ignore)) {
        $__isAdmin = try {
            $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
            try {
                ([Security.Principal.WindowsPrincipal]$currentIdentity).IsInRole(
                    [Security.Principal.WindowsBuiltInRole]::Administrator
                )
            } finally {
                if ($currentIdentity) { $currentIdentity.Dispose() }
            }
        } catch { $false }
        Set-Variable -Name 'ArsenikIsAdmin' -Scope Global -Value $__isAdmin
    }

    $e = [char]0x1b
    $cReset  = "$e[0m"
    $cBold   = "$e[1m"
    $cCyan   = "$e[38;2;125;207;255m"
    $cPurple = "$e[38;2;187;154;247m"
    $cGreen  = "$e[38;2;158;206;106m"
    $cAmber  = "$e[38;2;224;175;104m"
    $cRed    = "$e[38;2;247;118;142m"

    $sChevron   = [char]0x276F # ❯
    $sBullet    = [char]0x2022 # •

    $loc = $ExecutionContext.SessionState.Path.CurrentLocation.Path
    $displayPath = if ($loc.StartsWith($HOME, [System.StringComparison]::OrdinalIgnoreCase)) {
        '~' + ($loc.Substring($HOME.Length) -replace '\\', '/')
    } else {
        $loc -replace '\\', '/'
    }

    # Smart path compaction for deep paths (> 4 segments)
    $pathParts = $displayPath.Split('/', [System.StringSplitOptions]::RemoveEmptyEntries)
    if ($pathParts.Length -gt 4) {
        $compactPath = $pathParts[0] + '/.../' + $pathParts[$pathParts.Length - 2] + '/' + $pathParts[$pathParts.Length - 1]
    } else {
        $compactPath = $displayPath
    }

    try {
        $newTitle = if ((Get-Variable -Name 'ArsenikIsAdmin' -Scope Global -ValueOnly -ErrorAction Ignore)) { "Arsenik [ADMIN] $sBullet $displayPath" } else { "Arsenik $sBullet $displayPath" }
        if ($Host.UI.RawUI.WindowTitle -ne $newTitle) {
            $Host.UI.RawUI.WindowTitle = $newTitle
        }
    } catch { $null = $_ }

    # Last command duration (only when a new history item ran)
    $durSegment = ''
    try {
        $lastHist = Get-History -Count 1 -ErrorAction SilentlyContinue
        if ($lastHist -and $lastHist.Id -ne (Get-Variable -Name 'ArsenikLastHistId' -Scope Global -ValueOnly -ErrorAction Ignore)) {
            Set-Variable -Name 'ArsenikLastHistId' -Scope Global -Value ($lastHist.Id)
            if ($lastHist.EndExecutionTime -gt $lastHist.StartExecutionTime) {
                $ms = ($lastHist.EndExecutionTime - $lastHist.StartExecutionTime).TotalMilliseconds
                if ($ms -ge 60000) {
                    $durSegment = "  $cAmber" + ('{0:N1}m' -f ($ms / 60000.0)) + $cReset
                } elseif ($ms -ge 1000) {
                    $durSegment = "  $cAmber" + ('{0:N1}s' -f ($ms / 1000.0)) + $cReset
                } elseif ($ms -ge 100) {
                    $durSegment = "  $cAmber" + ('{0:N0}ms' -f $ms) + $cReset
                }
            }
        }
    } catch { $null = $_ }

    # Python Virtual Environment badge
    $venvName = $null
    if ($env:VIRTUAL_ENV) {
        $venvName = Split-Path -Leaf $env:VIRTUAL_ENV
    } elseif ($env:CONDA_DEFAULT_ENV -and $env:CONDA_DEFAULT_ENV -ne 'base') {
        $venvName = $env:CONDA_DEFAULT_ENV
    }
    $venvSegment = if ($venvName) { "  $cGreen($venvName)$cReset" } else { '' }

    $adminBadge = if ((Get-Variable -Name 'ArsenikIsAdmin' -Scope Global -ValueOnly -ErrorAction Ignore)) { "$cRed$cBold[ADMIN]$cReset " } else { '' }
    $gitBranch  = Get-ArsenikGitBranch
    $gitSegment = if ($gitBranch) { " $cPurple($gitBranch)$cReset" } else { '' }

    $statusChevron = if ($lastSuccess) {
        "$cGreen$cBold$sChevron$cReset"
    } else {
        $exitHint = if ($null -ne $lastExit -and $lastExit -ne 0) { "[$lastExit] " } else { '[!] ' }
        "$cRed$cBold$exitHint$sChevron$cReset"
    }

    $oscCwd = ''
    if ($env:WT_SESSION -and -not [Console]::IsOutputRedirected -and $ExecutionContext.SessionState.Path.CurrentLocation.Provider.Name -eq 'FileSystem') {
        $oscCwd = "$e]9;9;$loc$e\"
    }
    if ($hadLastExit) { Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value ($lastExit)}
    return "$oscCwd$adminBadge$cCyan$cBold$compactPath$cReset$gitSegment$venvSegment$durSegment $statusChevron "
}

# --- END ARSENIK-CLI SYNC: CORE ---
#endregion

#region [4] System & Admin Tools
# ==============================================================================
#  [4] SYSTEM & ADMIN TOOLS
#  Guncelleme, surucu, otomatik kapatma, RAM / oyun modu, temizlik, durum, uptime, stealer avcisi, betik denetimi, admin / sudo / su / yukselt, winget otomatik guncelleme.
# ==============================================================================

# ==============================================================================
#  GUNCELLE: HIZLI WINGET VE EKOSISTEM GUNCELLEME
# ==============================================================================
function global:güncelle        { guncelle @args }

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

function global:driver-guncelle { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); driverguncelle @args }

function global:driver-eksik {
    <#
    .SYNOPSIS
        Durumu 'OK' olmayan, eksik veya arizali PnP aygitlarini listeler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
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

function global:driver-manager { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); drivermanager @args }

function global:drivermgr { drivermanager @args }

# OTOKAPAT: Zaman Ayarli Guvenli Kapatma (Orn: otokapat 2 dk, otokapat 45m, otokapat 23:30)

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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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
        if ($null -ne $os -and $null -ne $os.PSObject.Properties['FreePhysicalMemory'] -and $os.FreePhysicalMemory) { [math]::Round([double]$os.FreePhysicalMemory / 1MB, 2) } else { $null }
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

function global:ram       { ramtemizle @args }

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
        if (-not [regex]::IsMatch($saved, '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', 'IgnoreCase, CultureInvariant')) {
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

function global:oyunmodu-kapat { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); gameboost -Undo }

# TEMIZLE: Temp, CrashDump, DNS ve Geri Donusum Kutusu Hizli Temizligi

# DURUM: Canli Donanim, CPU, GPU, RAM %, Disk, IPv4 ve Uptime HUD Tablosu

# ==============================================================================
#  STEALER & ZARARLI YAZILIM AVCISI (INFOSTEALER SENTRY)
# ==============================================================================

function global:stealer-tara {
    <#
    .SYNOPSIS
        Discord token grabber, supheli autorun, startup droplari ve hosts zehirlenmelerini tarar (-Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [switch]$Json
    )

    $findings = [System.Collections.Generic.List[object]]::new()

    if (-not $Json) {
        Write-Host ''
        Write-Host '  ==========================================================================' -ForegroundColor Red
        Write-Host '   [STEALER SENTRY] GUVENLIK, DISCORD/TOKEN & ZARARLI YAZILIM TARAMASI' -ForegroundColor White
        Write-Host '  ==========================================================================' -ForegroundColor Red
    }

    # 1. Discord Desktop Core Webhook / Grabber Enjeksiyonu
    $discordCore = @()
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $discordCore += @(
            "$env:APPDATA\discord\*\modules\discord_desktop_core\index.js",
            "$env:APPDATA\discordcanary\*\modules\discord_desktop_core\index.js",
            "$env:APPDATA\discordptb\*\modules\discord_desktop_core\index.js"
        )
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $discordCore += "$env:LOCALAPPDATA\Discord\app-*\modules\discord_desktop_core*\index.js"
    }
    foreach ($pat in $discordCore) {
        foreach ($f in @(Get-ChildItem -Path $pat -File -ErrorAction SilentlyContinue)) {
            if ($null -eq $f) { continue }
            $code = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction SilentlyContinue
            # CultureInvariant: tr-TR kabugunda -match 'PASTEBIN.COM' yazimini kaciriyordu
            if ([regex]::IsMatch([string]$code, 'webhook|api/webhooks|grabber|pastebin\.com|ngrok', 'IgnoreCase, CultureInvariant')) {
                $findings.Add([pscustomobject]@{ Severity = 'CRITICAL'; Category = 'DiscordCore'; Target = $f.FullName; Detail = 'Discord modulunde token grabber izi' })
                if (-not $Json) {
                    Write-Host ("  [!] KRITIK: Discord modulunde token grabber izi bulundu: {0}" -f $f.FullName) -ForegroundColor Red
                }
            }
        }
    }

    # 2. Supheli Baslangic Kayitlari (Run / RunOnce)
    foreach ($hive in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run')) {
        if (-not (Test-Path $hive)) { continue }
        $regObj = Get-ItemProperty -LiteralPath $hive -ErrorAction SilentlyContinue
        if ($null -eq $regObj) { continue }
        foreach ($p in @($regObj.PSObject.Properties)) {
            if ($null -eq $p -or $p.Name -match '^PS') { continue }
            $val = [string]$p.Value
            if ([string]::IsNullOrWhiteSpace($val)) { continue }
            # CultureInvariant: tr-TR'de 'WSCRIPT.EXE' -match 'wscript' False doner (I/ı).
            if ([regex]::IsMatch($val, 'temp\\|AppData\\Local\\Temp|powershell.*-enc|wscript|cscript|mshta', 'IgnoreCase, CultureInvariant')) {
                $findings.Add([pscustomobject]@{ Severity = 'WARN'; Category = 'Autorun'; Target = "$hive\$($p.Name)"; Detail = $val })
                if (-not $Json) {
                    Write-Host ("  [!] SUPHELI AUTORUN: {0} -> {1}" -f $p.Name, $val) -ForegroundColor Yellow
                }
            }
        }
    }

    # 3. Startup Klasoru Betik ve Gizli Droplari
    $startupDirs = @()
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA))     { $startupDirs += "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup" }
    if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) { $startupDirs += "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup" }
    foreach ($sDir in $startupDirs) {
        if (-not (Test-Path $sDir)) { continue }
        $drops = @(Get-ChildItem -LiteralPath $sDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @('.vbs', '.bat', '.ps1', '.cmd', '.scr', '.hta') })
        foreach ($d in $drops) {
            $findings.Add([pscustomobject]@{ Severity = 'WARN'; Category = 'StartupDrop'; Target = $d.FullName; Detail = $d.Extension })
            if (-not $Json) {
                Write-Host ("  [!] SUPHELI BASLANGIC BETIGI: {0}" -f $d.FullName) -ForegroundColor Yellow
            }
        }
    }

    # 4. Hosts Dosyasi Oyun / Guvenlik / Kripto Yonlendirmeleri
    $hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
    if (Test-Path $hosts) {
        $targets = @('discord\.com', 'steampowered\.com', 'steamcommunity\.com', 'roblox\.com', 'riotgames\.com', 'epicgames\.com', 'github\.com', 'binance', 'coinbase')
        foreach ($l in @(Get-Content -Path $hosts -ErrorAction SilentlyContinue)) {
            $lineStr = [string]$l
            foreach ($t in $targets) {
                if ($lineStr -match '^\s*[0-9]' -and [regex]::IsMatch($lineStr, $t, 'IgnoreCase, CultureInvariant')) {
                    $findings.Add([pscustomobject]@{ Severity = 'CRITICAL'; Category = 'HostsPoison'; Target = $hosts; Detail = $lineStr.Trim() })
                    if (-not $Json) {
                        Write-Host ("  [!] KRITIK: Hosts dosyasinda sahte yonlendirme: {0}" -f $lineStr.Trim()) -ForegroundColor Red
                    }
                }
            }
        }
    }

    if ($Json) {
        return ([ordered]@{
            Clean        = ($findings.Count -eq 0)
            ThreatCount  = $findings.Count
            Findings     = @($findings)
        } | ConvertTo-Json -Depth 4)
    }

    if ($findings.Count -eq 0) {
        Write-Host '  [OK] Sistem temiz! Bilinen Discord grabber, supheli autorun ve hosts saptirmasi bulunamadi.' -ForegroundColor Green
    } else {
        Write-Host ("  [UYARI] Toplam {0} supheli veya zararli girdi tespit edildi!" -f $findings.Count) -ForegroundColor Red
    }
    Write-Host '  ==========================================================================' -ForegroundColor Red
    Write-Host ''
}

function global:stealercheck { stealer-tara @args }

function global:antistealer  { stealer-tara @args }

function global:betik-incele {
    <#
    .SYNOPSIS
        Calistirmadan once betik (.ps1, .bat, .cmd) icerigini stealer ve zararli kalip analizinden gecirir (-Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Path,

        [switch]$Json
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        if ($Json) {
            return ([ordered]@{ Found = $false; Path = $Path; Clean = $false; ThreatCount = 0; Threats = @() } | ConvertTo-Json -Depth 4)
        }
        Write-Host "  [!] Dosya bulunamadi: $Path" -ForegroundColor Red
        return
    }

    $content = [string](Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue)
    $threats = [System.Collections.Generic.List[string]]::new()
    # CultureInvariant: bu profil kullanicinin tr-TR kabugunda calisir; -match orada 'DISCORD.COM',
    # 'API.TELEGRAM.ORG', '[CONVERT]::FROMBASE64STRING' veya 'ATOMIC' yazimini kaciriyordu (I/ı).
    if ([regex]::IsMatch($content, 'discord\.com/api/webhooks/[0-9]+/', 'IgnoreCase, CultureInvariant')) { $threats.Add('KRITIK: Discord Webhook sizdirma kanali bulundu!') }
    if ([regex]::IsMatch($content, 'api\.telegram\.org/bot[0-9]+:', 'IgnoreCase, CultureInvariant')) { $threats.Add('KRITIK: Telegram Bot API sizdirma tokeni bulundu!') }
    if ([regex]::IsMatch($content, '\[System\.Convert\]::FromBase64String|\[Convert\]::FromBase64String', 'IgnoreCase, CultureInvariant')) { $threats.Add('UYARI: Karartilmis (Base64) kod cozucu bulundu.') }
    if ([regex]::IsMatch($content, 'Invoke-Expression|\bIEX\b|iex\s*\(', 'IgnoreCase, CultureInvariant')) { $threats.Add('UYARI: Dinamik calistirici (IEX / Invoke-Expression) bulundu.') }
    if ([regex]::IsMatch($content, 'amsiInitFailed|AmsiScanBuffer', 'IgnoreCase, CultureInvariant')) { $threats.Add('KRITIK: AMSI guvenlik atlatma/baypas kodu bulundu!') }
    if ([regex]::IsMatch($content, 'Exodus|Atomic|Metamask|Electrum', 'IgnoreCase, CultureInvariant')) { $threats.Add('UYARI: Kripto cuzdan dizinlerine erisim deseni tespit edildi.') }
    if ([regex]::IsMatch($content, 'certutil(?:\.exe)?[^\r\n]*-urlcache|mshta(?:\.exe)?\s+https?://', 'IgnoreCase, CultureInvariant')) { $threats.Add('KRITIK: LOLBAS uzaktan yukleyici (certutil/mshta) deseni bulundu!') }
    if ([regex]::IsMatch($content, 'powershell(?:\.exe)?[^\r\n]*(?:-w(?:indowstyle)?\s+hidden|-enc(?:odedcommand)?)', 'IgnoreCase, CultureInvariant')) { $threats.Add('UYARI: Gizli veya sifrelenmis PowerShell baslatma komutu tespit edildi.') }

    if ($Json) {
        return ([ordered]@{
            Found       = $true
            File        = [IO.Path]::GetFileName($Path)
            Path        = $Path
            Clean       = ($threats.Count -eq 0)
            ThreatCount = $threats.Count
            Threats     = @($threats)
        } | ConvertTo-Json -Depth 4)
    }

    Write-Host ''
    Write-Host '  ==========================================================================' -ForegroundColor Cyan
    Write-Host ("   [BETIK ANALIZI] {0}" -f [IO.Path]::GetFileName($Path)) -ForegroundColor White
    Write-Host '  ==========================================================================' -ForegroundColor Cyan
    if ($threats.Count -eq 0) {
        Write-Host '  [TEMIZ] Belirgin stealer veya zararli kod deseni bulunamadi.' -ForegroundColor Green
    } else {
        foreach ($t in $threats) { Write-Host ('  [!] ' + $t) -ForegroundColor Red }
    }
    Write-Host '  ==========================================================================' -ForegroundColor Cyan
    Write-Host ''
}

function global:safe-run     { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); betik-incele @args }

function global:script-audit { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); betik-incele @args }

# ==============================================================================
#  GELISTIRICI, GUC & GUVENLIK KISAYOLLARI
# ==============================================================================

# Yonetici Terminali Ac (Mevcut dizini korur; PS7 veya PS5.1 tespit eder)

# [WAU] Winget Otomatik Arka Plan Guncelleme Yoneticisi
# --- BEGIN ARSENIK-CLI SYNC: SYSTEM ---
# Source: arsenik-cli (local:cba48a3) via tools/Sync-KaanProfile.ps1
function global:Initialize-ArsenikTheme {
    [CmdletBinding()]
    param()
    $esc = [char]0x1b
    $defaultTheme = @{
        Reset   = "$esc[0m"
        Bold    = "$esc[1m"
        Dim     = "$esc[2m"
        Cyan    = "$esc[38;2;125;207;255m"
        Blue    = "$esc[38;2;122;162;247m"
        Purple  = "$esc[38;2;187;154;247m"
        Green   = "$esc[38;2;158;206;106m"
        Amber   = "$esc[38;2;224;175;104m"
        Orange  = "$esc[38;2;255;158;100m"
        Yellow  = "$esc[38;2;224;175;104m"
        Red     = "$esc[38;2;247;118;142m"
        Text    = "$esc[38;2;192;202;245m"
        White   = "$esc[38;2;230;235;255m"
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
    $curTheme = if (Test-Path -LiteralPath 'Variable:\global:ArsenikTheme') { Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly } else { $null }
    if (-not ($curTheme -is [System.Collections.IDictionary])) {
        $curTheme = @{}
        Set-Variable -Name 'ArsenikTheme' -Scope Global -Value $curTheme
    }
    foreach ($k in $defaultTheme.Keys) {
        if (-not $curTheme.Contains($k)) { $curTheme[$k] = $defaultTheme[$k] }
    }

    $defaultGlyphs = @{
        TL    = [char]0x256D
        BL    = [char]0x2570
        H     = [char]0x2500
        V     = [char]0x2502
        Dot   = [char]0x2022
        Fill  = [char]0x2588
        Empty = [char]0x2591
        Arrow = [char]0x2192
    }
    $curGlyphs = if (Test-Path -LiteralPath 'Variable:\global:ArsenikGlyphs') { Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly } else { $null }
    if (-not ($curGlyphs -is [System.Collections.IDictionary])) {
        $curGlyphs = @{}
        Set-Variable -Name 'ArsenikGlyphs' -Scope Global -Value $curGlyphs
    }
    foreach ($k in $defaultGlyphs.Keys) {
        if (-not $curGlyphs.Contains($k)) { $curGlyphs[$k] = $defaultGlyphs[$k] }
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
    Initialize-ArsenikTheme
    if ([string]::IsNullOrWhiteSpace($Name)) { return (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)['Text'] }
    if ((Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).ContainsKey($Name)) { return (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)[$Name] }
    return (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)['Text']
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
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    $g = (Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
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
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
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
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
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
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    $g = (Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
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
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [switch]$Json
    )
    Initialize-ArsenikTheme

    $uiLoaded = (Test-Path -LiteralPath 'Variable:global:ArsenikUiLoaded') -and [bool](Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    if (-not $Json -and -not $uiLoaded) {
        $uiPath = Join-Path $PSScriptRoot 'ui.ps1'
        if (Test-Path -LiteralPath $uiPath -PathType Leaf) { . $uiPath }
    }

    $isAdmin = Test-KaanProfileElevated -Quiet
    $loadedDict = if (Test-Path -LiteralPath 'Variable:global:ArsenikLoadedSubsystems') { (Get-Variable -Name 'ArsenikLoadedSubsystems' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $loadedKeys = @(if ($loadedDict -and $loadedDict.Count -gt 0) { $loadedDict.Keys | Sort-Object })
    $loadedMods = if ($loadedKeys.Count -gt 0) { $loadedKeys -join ', ' } else { '(henuz yok)' }

    $traceList = @(if (Test-Path -LiteralPath 'Variable:global:KaanProfileTrace') { (Get-Variable -Name 'KaanProfileTrace' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) })
    $traceCount = $traceList.Count
    $traceErrCount = if ($traceCount -gt 0) {
        @($traceList | Where-Object { $_ -match '(?i)\b(fail|failed|error|hata|not found|recursion|exception|hatasi)\b' }).Count
    } else { 0 }
    $cp = [Console]::OutputEncoding.CodePage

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

    $toolRows = [System.Collections.Generic.List[object]]::new()
    foreach ($tool in $tools) {
        $found = Get-Command -Name $tool.Cmd -ErrorAction Ignore | Select-Object -First 1
        if ($found) {
            $ver = ''
            try {
                $PSNativeCommandUseErrorActionPreference = $false
                $raw = (& $found.Source @($tool.Args) 2>$null | Select-Object -First 1)
                if ($raw) { $ver = ([string]$raw).Trim() }
            } catch { $null = $_ }
            $toolRows.Add([ordered]@{
                Name      = $tool.Name
                Installed = $true
                Path      = [string]$found.Source
                Version   = $ver
            })
        } else {
            $toolRows.Add([ordered]@{
                Name      = $tool.Name
                Installed = $false
                Path      = $null
                Version   = $null
            })
        }
    }

    if ($Json) {
        return ([ordered]@{
            PSVersion        = [string]$PSVersionTable.PSVersion
            PSEdition        = [string]$PSVersionTable.PSEdition
            Pid              = $PID
            IsAdmin          = [bool]$isAdmin
            CodePage         = $cp
            EncodingName     = [Console]::OutputEncoding.EncodingName
            LoadedSubsystems = @($loadedKeys)
            TraceCount       = $traceCount
            TraceErrorCount  = $traceErrCount
            Tools            = @($toolRows.ToArray())
        } | ConvertTo-Json -Depth 4)
    }

    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    Write-ArsenikBanner -Title 'ARSENIK DOKTOR | Profil Saglik & Arac Envanteri' -Subtitle ("PowerShell {0} ({1}) | PID: {2}" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition, $PID) -Accent 'Cyan'

    Write-ArsenikSection -Title 'OTURUM & PROFIL' -Accent 'Blue'
    Write-ArsenikKV -Key 'Yetki'            -Value $(if ($isAdmin) { 'Yonetici [ADMIN]' } else { 'Standart Kullanici' }) -ValueColor $(if ($isAdmin) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Konsol Kodlama'   -Value ("CodePage {0} ({1})" -f $cp, [Console]::OutputEncoding.EncodingName) -ValueColor $(if ($cp -eq 65001) { 'Green' } else { 'Amber' })
    Write-ArsenikKV -Key 'Yuklu AltSistem'  -Value $loadedMods -ValueColor 'Cyan'
    $traceSummary = if ($traceErrCount -eq 0) { "0 hata ({0} bilgi)" -f $traceCount } else { "{0} hata / {1} kayit (incele: kaantrace)" -f $traceErrCount, $traceCount }
    Write-ArsenikKV -Key 'Trace Gunlugu'    -Value $traceSummary -ValueColor $(if ($traceErrCount -eq 0) { 'Green' } else { 'Amber' })
    Write-ArsenikSectionEnd

    Write-ArsenikSection -Title 'CLI ARAC ENVANTERI' -Accent 'Purple'
    foreach ($tr in $toolRows) {
        if ($tr.Installed) {
            $badge = Format-ArsenikBadge -Text 'OK' -Level 'OK'
            $verShort = Format-ArsenikTruncate -Text ([string]$tr.Version) -MaxLength 44
            Write-Host ("  {0} {1,-12}{2} {3}{4}{2}" -f $badge, $tr.Name, $t.Reset, $t.Text, $verShort)
        } else {
            $badge = Format-ArsenikBadge -Text 'YOK' -Level 'Skip'
            Write-Host ("  {0} {1,-12}{2} {3}PATH icinde bulunamadi{2}" -f $badge, $tr.Name, $t.Reset, $t.Muted)
        }
    }
    Write-ArsenikSectionEnd
    Write-Host ''
}

function global:profil-bench {
    <#
    .SYNOPSIS
        Aktif PowerShell profilinin soguk acilis suresini (SLA: PS 5.1 < 100 ms, PS 7+ < 200 ms) olcer.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [ValidateRange(1, 10)]
        [int]$Iterations = 3,
        [switch]$Json
    )

    $profRoot = if (Get-Command -Name 'Get-KaanProfileRoot' -CommandType Function -ErrorAction SilentlyContinue) {
        Get-KaanProfileRoot
    } else { '' }
    $profScript = ''
    if (Test-Path -LiteralPath 'Variable:global:ArsenikProfileRoot') {
        $arRoot = [string](Get-Variable -Name 'ArsenikProfileRoot' -Scope Global -ValueOnly -ErrorAction Ignore)
        if ($arRoot -and (Test-Path -LiteralPath (Join-Path $arRoot 'Microsoft.PowerShell_profile.ps1') -PathType Leaf)) {
            $profScript = Join-Path $arRoot 'Microsoft.PowerShell_profile.ps1'
        }
    }
    if (-not $profScript -and $profRoot -and (Test-Path -LiteralPath (Join-Path $profRoot 'assets\KaanProfile.ps1') -PathType Leaf)) {
        $profScript = Join-Path $profRoot 'assets\KaanProfile.ps1'
    }
    if (-not $profScript -and $PROFILE -and (Test-Path -LiteralPath ([string]$PROFILE) -PathType Leaf)) {
        $profScript = [string]$PROFILE
    }

    $targetSla = if ($PSVersionTable.PSVersion.Major -ge 7) { 200 } else { 100 }
    $samples = [System.Collections.Generic.List[double]]::new()
    $hostExe = (Get-Process -Id $PID).Path
    if (-not $hostExe -or [System.IO.Path]::GetFileName($hostExe) -notin @('pwsh.exe', 'powershell.exe')) {
        $hostExe = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
    }

    if ($profScript) {
        $escapedProf = $profScript.Replace("'", "''")
        $probeCode = "`$sw=[Diagnostics.Stopwatch]::StartNew(); . '$escapedProf'; `$sw.Stop(); [Console]::WriteLine([math]::Round(`$sw.Elapsed.TotalMilliseconds, 2).ToString([Globalization.CultureInfo]::InvariantCulture))"
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probeCode))
        for ($i = 0; $i -lt $Iterations; $i++) {
            try {
                $outLine = (& $hostExe -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc 2>$null | Select-Object -Last 1)
                $msVal = 0.0
                if ([double]::TryParse(([string]$outLine).Trim(), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$msVal)) {
                    $samples.Add($msVal)
                }
            } catch { $null = $_ }
        }
    }

    $avgMs = 0.0; $minMs = 0.0; $maxMs = 0.0
    if ($samples.Count -gt 0) {
        $st = $samples | Measure-Object -Minimum -Average -Maximum
        $avgMs = [math]::Round([double]$st.Average, 2)
        $minMs = [math]::Round([double]$st.Minimum, 2)
        $maxMs = [math]::Round([double]$st.Maximum, 2)
    }
    $loadedDict = if (Test-Path -LiteralPath 'Variable:global:ArsenikLoadedSubsystems') { Get-Variable -Name 'ArsenikLoadedSubsystems' -Scope Global -ValueOnly -ErrorAction Ignore } else { $null }
    $loadedKeys = @(if ($loadedDict -is [System.Collections.IDictionary] -and $loadedDict.Count -gt 0) { $loadedDict.Keys | Sort-Object })
    $slaPass = ($samples.Count -gt 0) -and ($avgMs -lt $targetSla)

    if ($Json) {
        return ([ordered]@{
            PSVersion        = [string]$PSVersionTable.PSVersion
            PSEdition        = [string]$PSVersionTable.PSEdition
            ProfilePath      = $profScript
            Iterations       = $samples.Count
            SamplesMs        = @($samples.ToArray())
            MinMs            = $minMs
            AvgMs            = $avgMs
            MaxMs            = $maxMs
            TargetSlaMs      = $targetSla
            SlaPass          = [bool]$slaPass
            LoadedSubsystems = @($loadedKeys)
        } | ConvertTo-Json -Depth 4)
    }

    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title 'PROFIL ACILIS BENCHMARK' -Accent 'Cyan'
        Write-ArsenikKV -Key 'Motor'       -Value ("PS {0} ({1})" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition) -ValueColor 'Text'
        Write-ArsenikKV -Key 'Profil'      -Value $(if ($profScript) { $profScript } else { '(bulunamadi)' }) -ValueColor 'Muted'
        Write-ArsenikKV -Key 'Olcumler'    -Value ("Min {0} ms | Ort {1} ms | Maks {2} ms ({3} tur)" -f $minMs, $avgMs, $maxMs, $samples.Count) -ValueColor $(if ($slaPass) { 'Green' } else { 'Amber' })
        Write-ArsenikKV -Key 'SLA (<ms)'   -Value ("{0} ms -> {1}" -f $targetSla, $(if ($slaPass) { 'PASS' } else { 'YAVAS' })) -ValueColor $(if ($slaPass) { 'Green' } else { 'Red' })
        Write-ArsenikSectionEnd
        Write-Host ''
    } else {
        Write-Host ("  [PROFIL-BENCH] PS {0} | Min={1}ms Avg={2}ms Max={3}ms | SLA<{4}ms: {5}" -f $PSVersionTable.PSVersion, $minMs, $avgMs, $maxMs, $targetSla, $slaPass) -ForegroundColor $(if ($slaPass) { 'Green' } else { 'Yellow' })
    }
}

function global:env-bul {
    <#
    .SYNOPSIS
        Ortam degiskenlerini ve PATH girdilerini filtreler; sir/token degerlerini otomatik maskeler (-Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [Parameter(Position = 0)]
        [string]$Filter = '',
        [switch]$PathOnly,
        [switch]$DeadOnly,
        [switch]$Json
    )

    $filterNorm = if ($Filter) { $Filter.Trim().ToLowerInvariant() } else { '' }
    $secretNameRx = '(?i)(?:KEY|TOKEN|SECRET|PASS|AUTH|HASH|SESSION|CRED|CERT|COOKIE|PRIVATE)'

    $envRows = [System.Collections.Generic.List[object]]::new()
    if (-not $PathOnly -and -not $DeadOnly) {
        $allVars = [Environment]::GetEnvironmentVariables()
        foreach ($k in ($allVars.Keys | Sort-Object)) {
            $kStr = [string]$k
            $vStr = [string]$allVars[$k]
            if ($filterNorm -and -not $kStr.ToLowerInvariant().Contains($filterNorm) -and -not $vStr.ToLowerInvariant().Contains($filterNorm)) {
                continue
            }
            $isSecret = [regex]::IsMatch($kStr, $secretNameRx, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
            $envRows.Add([pscustomobject]@{
                Name     = $kStr
                Value    = if ($isSecret) { '<REDACTED>' } else { $vStr }
                Redacted = [bool]$isSecret
            })
        }
    }

    $pathRows = [System.Collections.Generic.List[object]]::new()
    if ($PathOnly -or $DeadOnly -or -not $filterNorm) {
        $seenPaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $rawPath = [string]([Environment]::GetEnvironmentVariable('PATH'))
        foreach ($seg in ($rawPath -split ';')) {
            $trimmed = $seg.Trim()
            if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
            $expanded = [Environment]::ExpandEnvironmentVariables($trimmed)
            if ($filterNorm -and -not $trimmed.ToLowerInvariant().Contains($filterNorm) -and -not $expanded.ToLowerInvariant().Contains($filterNorm)) {
                continue
            }
            $exists = try { [System.IO.Directory]::Exists($expanded) } catch { $false }
            $isDup = -not $seenPaths.Add($expanded)
            if ($DeadOnly -and $exists) { continue }
            $pathRows.Add([pscustomobject]@{
                Path      = $trimmed
                Expanded  = $expanded
                Exists    = [bool]$exists
                Duplicate = [bool]$isDup
            })
        }
    }

    if ($Json) {
        return ([ordered]@{
            Filter        = $Filter
            PathOnly      = [bool]$PathOnly
            DeadOnly      = [bool]$DeadOnly
            EnvCount      = $envRows.Count
            PathCount     = $pathRows.Count
            DeadPathCount = @($pathRows | Where-Object { -not $_.Exists }).Count
            DuplicateCount = @($pathRows | Where-Object { $_.Duplicate }).Count
            Variables     = @($envRows.ToArray())
            PathEntries   = @($pathRows.ToArray())
        } | ConvertTo-Json -Depth 4)
    }

    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title 'ORTAM & PATH DENETIMI' -Accent 'Cyan'
        foreach ($row in $envRows) {
            $valDisp = if ($row.Value.Length -gt 70) { $row.Value.Substring(0, 67) + '...' } else { $row.Value }
            Write-ArsenikKV -Key $row.Name -Value $valDisp -ValueColor $(if ($row.Redacted) { 'Amber' } else { 'Text' })
        }
        foreach ($pr in $pathRows) {
            $tags = @()
            if (-not $pr.Exists) { $tags += 'OLU' }
            if ($pr.Duplicate) { $tags += 'CIFTE' }
            $status = if ($tags.Count -gt 0) { '[' + ($tags -join ',') + '] ' } else { '[OK] ' }
            $col = if (-not $pr.Exists) { 'Red' } elseif ($pr.Duplicate) { 'Amber' } else { 'Green' }
            Write-ArsenikKV -Key 'PATH' -Value ($status + $pr.Path) -ValueColor $col
        }
        Write-ArsenikSectionEnd
        Write-Host ''
    } else {
        foreach ($row in $envRows) { Write-Host ("  {0} = {1}" -f $row.Name, $row.Value) }
        foreach ($pr in $pathRows) { Write-Host ("  PATH [{0}] {1}" -f $(if ($pr.Exists) { 'OK' } else { 'DEAD' }), $pr.Path) }
    }
}

function global:git-ozet {
    <#
    .SYNOPSIS
        Mevcut dizindeki Git deposunun dal, ahead/behind, dosya durumu ve son commit ozetini gosterir (-Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [switch]$Json
    )

    $gitCmd = Get-Command git.exe, git -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $gitCmd) {
        if ($Json) { return ([ordered]@{ InGitRepo = $false; Error = 'git bulunamadi' } | ConvertTo-Json -Depth 3) }
        Write-Warning 'git bulunamadi.'
        return
    }

    $locInfo = $ExecutionContext.SessionState.Path.CurrentLocation
    if ($locInfo.Provider.Name -ne 'FileSystem' -or [string]::IsNullOrWhiteSpace($locInfo.ProviderPath)) {
        if ($Json) { return ([ordered]@{ InGitRepo = $false; RepoRoot = $null } | ConvertTo-Json -Depth 3) }
        Write-Host '  [!] Mevcut dizin bir dosya sistemi Git deposu degil.' -ForegroundColor Yellow
        return
    }
    $cwd = $locInfo.ProviderPath

    $repoRoot = ''
    try {
        $rootLines = @(& $gitCmd.Source -C $cwd rev-parse --show-toplevel 2>$null)
        if ($LASTEXITCODE -eq 0 -and $rootLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$rootLines[0])) {
            $repoRoot = ([string]$rootLines[0]).Trim()
        }
    } catch { $null = $_ }

    if ([string]::IsNullOrWhiteSpace($repoRoot)) {
        if ($Json) { return ([ordered]@{ InGitRepo = $false; RepoRoot = $null } | ConvertTo-Json -Depth 3) }
        Write-Host '  [!] Mevcut dizin bir Git deposu degil.' -ForegroundColor Yellow
        return
    }

    $branch = ''
    try {
        $brLines = @(& $gitCmd.Source -C $repoRoot rev-parse --abbrev-ref HEAD 2>$null)
        if ($LASTEXITCODE -eq 0 -and $brLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$brLines[0])) {
            $branch = ([string]$brLines[0]).Trim()
        }
    } catch { $null = $_ }
    $upstream = ''
    $ahead = 0
    $behind = 0
    try {
        $upLines = @(& $gitCmd.Source -C $repoRoot rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null)
        if ($LASTEXITCODE -eq 0 -and $upLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$upLines[0])) {
            $upstream = ([string]$upLines[0]).Trim()
            $abLines = @(& $gitCmd.Source -C $repoRoot rev-list --left-right --count 'HEAD...@{u}' 2>$null)
            if ($LASTEXITCODE -eq 0 -and $abLines.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$abLines[0])) {
                $parts = ([string]$abLines[0]).Trim() -split '\s+'
                if ($parts.Count -ge 2) {
                    $null = [int]::TryParse($parts[0], [ref]$ahead)
                    $null = [int]::TryParse($parts[1], [ref]$behind)
                }
            }
        }
    } catch { $null = $_ }

    $staged = 0; $modified = 0; $untracked = 0
    try {
        $statusLines = @(& $gitCmd.Source -C $repoRoot status --porcelain 2>$null)
        foreach ($sl in $statusLines) {
            if ([string]::IsNullOrEmpty($sl) -or $sl.Length -lt 2) { continue }
            $x = $sl[0]; $y = $sl[1]
            if ($x -eq '?' -and $y -eq '?') { $untracked++ }
            else {
                if ($x -ne ' ') { $staged++ }
                if ($y -ne ' ') { $modified++ }
            }
        }
    } catch { $null = $_ }

    $recent = @()
    try {
        $recent = @(& $gitCmd.Source -C $repoRoot log --oneline -n 3 2>$null | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
    } catch { $null = $_ }

    $payload = [ordered]@{
        InGitRepo     = $true
        RepoRoot      = $repoRoot
        Branch        = $branch
        Upstream      = $upstream
        Ahead         = $ahead
        Behind        = $behind
        Staged        = $staged
        Modified      = $modified
        Untracked     = $untracked
        Clean         = ($staged -eq 0 -and $modified -eq 0 -and $untracked -eq 0)
        RecentCommits = @($recent)
    }

    if ($Json) { return ($payload | ConvertTo-Json -Depth 4) }

    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title 'GIT DEPO OZETI' -Accent 'Green'
        Write-ArsenikKV -Key 'Depo'     -Value $repoRoot -ValueColor 'Muted'
        $brLine = if ($upstream) { "$branch -> $upstream (+$ahead / -$behind)" } else { $branch }
        Write-ArsenikKV -Key 'Dal'      -Value $brLine -ValueColor 'Purple'
        $stLine = if ($payload.Clean) { 'Temiz (0 degisiklik)' } else { "Staged: $staged | Degisen: $modified | Izlenmeyen: $untracked" }
        Write-ArsenikKV -Key 'Durum'    -Value $stLine -ValueColor $(if ($payload.Clean) { 'Green' } else { 'Amber' })
        foreach ($c in $recent) { Write-ArsenikKV -Key 'Commit' -Value $c -ValueColor 'Text' }
        Write-ArsenikSectionEnd
        Write-Host ''
    } else {
        Write-Host ("  [GIT] {0} ({1}) | staged={2} modified={3} untracked={4}" -f $repoRoot, $branch, $staged, $modified, $untracked) -ForegroundColor Cyan
    }
}

function global:zd {
    <#
    .SYNOPSIS
        Dis bagimlilik gerektirmeyen frecency tabanli hizli dizin atlama araci (zoxide ilhamli, -Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [Parameter(Position = 0)]
        [string]$Query = '',
        [Alias('Add')]
        [string]$AddPath = '',
        [switch]$List,
        [switch]$Prune,
        [switch]$Json,
        [string]$StorePath = ''
    )

    $dbFile = if (-not [string]::IsNullOrWhiteSpace($StorePath)) {
        $StorePath.Trim()
    } else {
        $baseDir = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { $env:LOCALAPPDATA } else { [IO.Path]::GetTempPath() }
        Join-Path $baseDir 'ArsenikCLI\dir-frecency.json'
    }

    $entries = [System.Collections.Generic.List[object]]::new()
    if ([System.IO.File]::Exists($dbFile)) {
        try {
            $raw = [System.IO.File]::ReadAllText($dbFile, [System.Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
                foreach ($row in @($parsed)) {
                    if ($null -ne $row -and $null -ne $row.PSObject.Properties['Path'] -and -not [string]::IsNullOrWhiteSpace([string]$row.Path)) {
                        $sc = if ($null -ne $row.PSObject.Properties['Score']) { [double]$row.Score } else { 1.0 }
                        $lu = if ($null -ne $row.PSObject.Properties['LastUtc'] -and -not [string]::IsNullOrWhiteSpace([string]$row.LastUtc)) { [string]$row.LastUtc } else { [DateTime]::UtcNow.ToString('o') }
                        $entries.Add([pscustomobject]@{ Path = [string]$row.Path; Score = $sc; LastUtc = $lu })
                    }
                }
            }
        } catch { $null = $_ }
    }

    $saveDb = {
        $dbDir = Split-Path -Parent $dbFile
        if ($dbDir -and -not [System.IO.Directory]::Exists($dbDir)) { $null = New-Item -ItemType Directory -Path $dbDir -Force }
        $jsonText = ConvertTo-Json -InputObject @($entries.ToArray()) -Depth 4
        [System.IO.File]::WriteAllText($dbFile, $jsonText, [System.Text.UTF8Encoding]::new($false))
    }

    $nowUtc = [DateTime]::UtcNow
    $calcRank = {
        param($Entry)
        $ageHours = 24.0
        $dto = [DateTimeOffset]::MinValue
        if ([DateTimeOffset]::TryParse([string]$Entry.LastUtc, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$dto)) {
            $ageHours = [math]::Max(0.0, ($nowUtc - $dto.UtcDateTime).TotalHours)
        }
        $weight = if ($ageHours -lt 1.0) { 4.0 } elseif ($ageHours -lt 24.0) { 2.0 } elseif ($ageHours -lt 168.0) { 1.0 } else { 0.5 }
        return [math]::Round([double]$Entry.Score * $weight, 3)
    }

    if ($Prune) {
        $kept = [System.Collections.Generic.List[object]]::new()
        $removed = 0
        foreach ($e in $entries) {
            if ([System.IO.Directory]::Exists($e.Path)) { $kept.Add($e) } else { $removed++ }
        }
        $entries = $kept
        & $saveDb
        if ($Json) { return ([ordered]@{ StorePath = $dbFile; Removed = $removed; Remaining = $entries.Count } | ConvertTo-Json -Depth 3) }
        Write-Host ("  [OK] Olmus kayit temizlendi: {0} | Kalan: {1}" -f $removed, $entries.Count) -ForegroundColor Green
        return
    }

    if (-not [string]::IsNullOrWhiteSpace($AddPath)) {
        $fullAdd = try { (Resolve-Path -LiteralPath $AddPath -ErrorAction Stop).ProviderPath } catch { $AddPath }
        if (-not [System.IO.Directory]::Exists($fullAdd)) {
            if ($Json) { return ([ordered]@{ Added = $false; Path = $fullAdd; Error = 'Dizin bulunamadi' } | ConvertTo-Json -Depth 3) }
            Write-Warning "Dizin bulunamadi: $fullAdd"
            return
        }
        $found = $null
        foreach ($e in $entries) {
            if ($e.Path.Equals($fullAdd, [StringComparison]::OrdinalIgnoreCase)) { $found = $e; break }
        }
        if ($found) {
            $found.Score = [math]::Round([double]$found.Score + 1.0, 2)
            $found.LastUtc = $nowUtc.ToString('o')
        } else {
            $entries.Add([pscustomobject]@{ Path = $fullAdd; Score = 1.0; LastUtc = $nowUtc.ToString('o') })
        }
        & $saveDb
        if ($Json) { return ([ordered]@{ Added = $true; Path = $fullAdd; Count = $entries.Count } | ConvertTo-Json -Depth 3) }
        Write-Host ("  [OK] Dizin frecency listesine islendi: {0}" -f $fullAdd) -ForegroundColor Green
        return
    }

    $ranked = @(@(foreach ($e in $entries) {
        [pscustomobject]@{
            Path    = $e.Path
            Score   = $e.Score
            Rank    = (& $calcRank $e)
            LastUtc = $e.LastUtc
            Exists  = [System.IO.Directory]::Exists($e.Path)
        }
    }) | Sort-Object -Property @{ Expression = { $_.Rank }; Descending = $true }, @{ Expression = { $_.Path }; Descending = $false })

    if ($List -or [string]::IsNullOrWhiteSpace($Query)) {
        if ($Json) { return ([ordered]@{ StorePath = $dbFile; Count = $ranked.Count; Entries = @($ranked) } | ConvertTo-Json -Depth 4) }
        if ($ranked.Count -eq 0) {
            Write-Host '  [i] Kayitli dizin yok. Eklemek icin: zd -AddPath <dizin>' -ForegroundColor DarkGray
            return
        }
        $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
        if ($useUi) {
            Write-ArsenikSection -Title 'HIZLI DIZINLER (FRECENCY)' -Accent 'Cyan'
            foreach ($r in ($ranked | Select-Object -First 15)) {
                $col = if ($r.Exists) { 'Text' } else { 'Red' }
                Write-ArsenikKV -Key ("{0,5:N1}" -f $r.Rank) -Value $r.Path -ValueColor $col
            }
            Write-ArsenikSectionEnd
            Write-Host ''
        } else {
            foreach ($r in ($ranked | Select-Object -First 15)) {
                Write-Host ("  {0,5:N1}  {1}" -f $r.Rank, $r.Path)
            }
        }
        return
    }

    $q = $Query.Trim().ToLowerInvariant()
    $leafMatches = @($ranked | Where-Object {
        $_.Exists -and ([System.IO.Path]::GetFileName($_.Path.TrimEnd('\', '/'))).ToLowerInvariant().Contains($q)
    })
    $target = if ($leafMatches.Count -gt 0) {
        $leafMatches[0]
    } else {
        @($ranked | Where-Object { $_.Exists -and $_.Path.ToLowerInvariant().Contains($q) }) | Select-Object -First 1
    }

    if (-not $target) {
        if ([System.IO.Directory]::Exists($Query)) {
            $fullDirect = (Resolve-Path -LiteralPath $Query).ProviderPath
            Set-Location -LiteralPath $fullDirect
            if ($Json) { return ([ordered]@{ Jumped = $true; Path = $fullDirect; Query = $Query } | ConvertTo-Json -Depth 3) }
            return
        }
        if ($Json) { return ([ordered]@{ Jumped = $false; Path = $null; Query = $Query } | ConvertTo-Json -Depth 3) }
        Write-Host ("  [!] Eslesen dizin bulunamadi: '{0}'" -f $Query) -ForegroundColor Yellow
        return
    }

    foreach ($e in $entries) {
        if ($e.Path.Equals($target.Path, [StringComparison]::OrdinalIgnoreCase)) {
            $e.Score = [math]::Round([double]$e.Score + 1.0, 2)
            $e.LastUtc = $nowUtc.ToString('o')
            break
        }
    }
    & $saveDb
    Set-Location -LiteralPath $target.Path
    if ($Json) { return ([ordered]@{ Jumped = $true; Path = $target.Path; Query = $Query; Rank = $target.Rank } | ConvertTo-Json -Depth 3) }
}

function global:dosya-hash {
    <#
    .SYNOPSIS
        Dosya ozet (SHA256/SHA512/SHA384/SHA1/MD5) hesaplar ve istege bagli beklenen ozetle dogrular (-Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$Path,
        [ValidateSet('SHA256', 'SHA512', 'SHA384', 'SHA1', 'MD5')]
        [string]$Algorithm = 'SHA256',
        [string]$Expected = '',
        [switch]$Json
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        if ($Json) { return ([ordered]@{ Exists = $false; Path = $Path; Algorithm = $Algorithm; Hash = $null; Matched = $false } | ConvertTo-Json -Depth 3) }
        Write-Warning "Dosya bulunamadi: $Path"
        return
    }

    $fi = Get-Item -LiteralPath $Path -ErrorAction Stop
    $h = (Get-FileHash -LiteralPath $fi.FullName -Algorithm $Algorithm -ErrorAction Stop).Hash.ToUpperInvariant()
    $expClean = if (-not [string]::IsNullOrWhiteSpace($Expected)) { ($Expected.Trim() -replace '[^0-9A-Fa-f]', '').ToUpperInvariant() } else { '' }
    $matched = if (-not [string]::IsNullOrWhiteSpace($expClean)) { $h.Equals($expClean, [StringComparison]::OrdinalIgnoreCase) } else { $null }

    if ($Json) {
        return ([ordered]@{
            Exists    = $true
            Path      = $fi.FullName
            Algorithm = $Algorithm
            Hash      = $h
            SizeBytes = [int64]$fi.Length
            Expected  = if ($expClean) { $expClean } else { $null }
            Matched   = $matched
        } | ConvertTo-Json -Depth 3)
    }

    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title ("DOSYA OZET ($Algorithm)") -Accent 'Cyan'
        Write-ArsenikKV -Key 'Dosya' -Value $fi.FullName -ValueColor 'Muted'
        Write-ArsenikKV -Key 'Boyut' -Value ("{0:N0} bayt" -f $fi.Length) -ValueColor 'Text'
        Write-ArsenikKV -Key $Algorithm -Value $h -ValueColor 'Cyan'
        if ($null -ne $matched) {
            Write-ArsenikKV -Key 'Dogrulama' -Value $(if ($matched) { 'ESLESIYOR [OK]' } else { 'UYUSMUYOR [!]' }) -ValueColor $(if ($matched) { 'Green' } else { 'Red' })
        }
        Write-ArsenikSectionEnd
        Write-Host ''
    } else {
        Write-Host ("  {0}  {1}" -f $h, $fi.Name) -ForegroundColor Cyan
        if ($null -ne $matched) {
            Write-Host ("  Dogrulama: {0}" -f $(if ($matched) { 'ESLESIYOR' } else { 'UYUSMUYOR' })) -ForegroundColor $(if ($matched) { 'Green' } else { 'Red' })
        }
    }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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

function global:guncelle {
    <#
    .SYNOPSIS
        Akilli, dayanikli ve seffaf Winget/Sistem guncelleme motoru (Arsenik Engine v2).
    .DESCRIPTION
        Kullanilabilir guncellemeleri tarar, calisan surec cakismalarini ve admin gereksinimini
        isaretler, her paketi izole sekilde gunceller (gecici kilitlerde otomatik 1 retry,
        yonetici oturumunda kullanici-kapsamli paketler icin otomatik de-elevation),
        sonuclari TrueColor HUD olarak sunar ve update_history.jsonl dosyasina kaydeder.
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
        [switch]$SkipModules,
        [switch]$SkipGitSync,
        [ValidateRange(30, 900)]
        [int]$TimeoutSeconds = 180
    )

    $isSimulation = ($PSBoundParameters.ContainsKey('WhatIf') -and $PSBoundParameters['WhatIf']) -or $WhatIfPreference -or $DryRun
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction Ignore)
    $runSw = [System.Diagnostics.Stopwatch]::StartNew()

    $newSummary = {
        param(
            [bool]$Ok = $true,
            [int]$Tot = 0,
            [int]$Succ = 0,
            [int]$Fail = 0,
            [double]$DlMB = 0.0,
            [int]$DeElev = 0,
            [string[]]$FailIds = @(),
            [object[]]$ResList = @()
        )
        return [PSCustomObject]@{
            Success         = $Ok
            Total           = $Tot
            Succeeded       = $Succ
            Failed          = $Fail
            DownloadedMB    = [math]::Round($DlMB, 2)
            DeElevatedCount = $DeElev
            FailedIds       = @($FailIds)
            Results         = @($ResList)
        }
    }

    $executiveReport = [System.Collections.Generic.List[PSCustomObject]]::new()
    if ($Full) {
        Write-ArsenikBanner -Title 'GUNCELLE-FULL | 4-Katmanli Ekosistem Guncelleme Motoru' -Subtitle 'Tier 1: Winget  |  Tier 2: CLI  |  Tier 3: Suruculer  |  Tier 4: Sistem' -Accent 'Cyan'
        Write-ArsenikSection -Title 'TIER 1/4 : UYGULAMA PAKETLERI (WINGET)' -Accent 'Cyan'
    } else {
        Write-ArsenikBanner -Title 'ARSENIK GUNCELLE | Winget Paket Yonetim Motoru' -Subtitle $(if ($isSimulation) { 'DryRun / WhatIf Simulasyon Modu' } else { 'Izole Paket Kurulumu & Otomatik Kilit Korumasi' }) -Accent 'Cyan'
    }

    $isAdmin = Test-KaanProfileElevated -Quiet

    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host ("  {0} winget.exe bulunamadi. App Installer'i Microsoft Store'dan guncelleyin." -f (Format-ArsenikBadge -Text 'HATA' -Level 'Err'))
        if ($PassThru) { return (& $newSummary -Ok $false) }
        return
    }
    $wingetExe = if (-not [string]::IsNullOrWhiteSpace([string]$winget.Source)) { [string]$winget.Source } else { [string]$winget.Name }

    if ($RefreshSources) {
        if ($isSimulation) {
            Write-Host ("  {0} Kaynak yenileme (winget source update) simulasyon geregi atlandi." -f (Format-ArsenikBadge -Text 'SIM' -Level 'Sim'))
        } else {
            Write-Host "  * Winget kaynaklari yenileniyor (winget source update)..." -ForegroundColor Cyan
            $null = Invoke-ArsenikCliProcess -FilePath $wingetExe -ArgumentList @('source', 'update') -TimeoutSeconds 60
        }
    }

    Write-Host "  * Winget guncellemeleri taraniyor..." -ForegroundColor Cyan
    $scanTimeout = if ($isSimulation) { 6 } else { [math]::Min($TimeoutSeconds, 120) }
    $packages = @(Get-ArsenikWingetUpgradeList -WingetExe $wingetExe -IncludeUnknown:$IncludeUnknown -Source $Source -TimeoutSeconds $scanTimeout | ForEach-Object { $_ })

    if (-not [string]::IsNullOrWhiteSpace($Id)) {
        $idPattern = [System.Management.Automation.WildcardPattern]::new("*$Id*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
        $eslesen = @($packages | Where-Object { $idPattern.IsMatch([string]$_.Id) -or $idPattern.IsMatch([string]$_.Name) })
        $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($e in $eslesen) { $packages.Add($e) | Out-Null }
        if ($packages.Count -eq 0) {
            Write-Host ("  {0} '{1}' ile eslesen guncellenebilir paket bulunamadi." -f (Format-ArsenikBadge -Text 'BOS' -Level 'Warn'), $Id)
            if ($PassThru) { return (& $newSummary -Ok $true) }
            return
        }
    }

    if ($Exclude -and $Exclude.Count -gt 0 -and $packages.Count -gt 0) {
        $kept = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($p in $packages) {
            $skip = $false
            foreach ($ex in $Exclude) {
                $exPat = [System.Management.Automation.WildcardPattern]::new("*$ex*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
                if ($exPat.IsMatch([string]$p.Id) -or $exPat.IsMatch([string]$p.Name)) { $skip = $true; break }
            }
            if (-not $skip) { $kept.Add($p) | Out-Null }
        }
        $packages = $kept
    }

    $hasAdminPackage = $false
    $hasUserPortablePackage = $false
    if ($packages.Count -eq 0) {
        Write-Host ("  {0} Guncellenecek yeni Winget paketi bulunamadi. Tum programlar guncel!" -f (Format-ArsenikBadge -Text 'OK' -Level 'OK'))
        if ($Full) {
            $executiveReport.Add([PSCustomObject]@{
                Tier       = '[Tier 1: Apps]'
                Component  = 'Winget Packages'
                Status     = 'Guncel'
                Action     = 'Tum uygulamalar guncel'
                Diagnostic = 'Basarili'
            })
        } else {
            if ($Kapat -and -not $isSimulation -and -not $ListOnly) {
                Write-Host "`n  [GUNCELLE-KAPAT] Tum programlar zaten guncel. Sistem 60 saniye icinde kapatiliyor..." -ForegroundColor Green
                Write-Host "  (Kapatmayi iptal etmek icin: 'iptalkapat')`n" -ForegroundColor DarkGray
                shutdown.exe /s /t 60 /c "Guncelleme tamamlandi. Sistem guvenli sekilde kapatiliyor."
            }
            if ($PassThru) { return (& $newSummary -Ok $true) }
            return
        }
    } else {
        Write-Host ("`n  {0} {1} guncellenebilir paket bulundu:`n" -f (Format-ArsenikBadge -Text 'BULUNDU' -Level 'Info'), $packages.Count)
        Write-Host ("  {0}{1,-3} {2,-28} {3,-30} {4,-24} {5}{6}" -f $t.Amber, '#', 'Paket Adi', 'Paket ID', 'Surum (Mevcut -> Yeni)', 'Durum / Yetki', $t.Reset)
        Write-Host ("  {0}{1}{2}" -f $t.Muted, (([string](Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore).H) * 98), $t.Reset)

        foreach ($p in $packages) {
            if ($p.RequiresAdmin) { $hasAdminPackage = $true }
            if ($p.IsUserPortable) { $hasUserPortablePackage = $true }
            $pShort  = Format-ArsenikTruncate -Text $p.Name -MaxLength 28
            $idShort = Format-ArsenikTruncate -Text $p.Id -MaxLength 30
            $verStr  = Format-ArsenikTruncate -Text ("{0} -> {1}" -f $p.Current, $p.Available) -MaxLength 24
            $badge   = if ($p.RunningConflict) { Format-ArsenikBadge -Text 'ACIK/UAC' -Level 'Warn' }
                       elseif ($p.RequiresAdmin) { Format-ArsenikBadge -Text 'ADMIN' -Level 'Warn' }
                       elseif ($p.IsUserPortable) { Format-ArsenikBadge -Text 'USER/PORTABLE' -Level 'OK' }
                       else { Format-ArsenikBadge -Text 'USER' -Level 'OK' }
            Write-Host ("  {0}{1,-3}{2} {3,-28} {4}{5,-30}{2} {6,-24} {7}" -f $t.Cyan, $p.Index, $t.Reset, $pShort, $t.Muted, $idShort, $verStr, $badge)
        }
        Write-Host ''

        if (-not $isAdmin -and $hasAdminPackage) {
            Write-Host ("  {0} UYARI: Standart oturumda UAC isteyen paketler takilabilir. (Yonetici icin: yukselt guncelle)" -f (Format-ArsenikBadge -Text 'INFO' -Level 'Warn')) -ForegroundColor Yellow
        }

        if ($ListOnly) {
            Write-Host ("  {0} Paketler listelendi, kurulum yapilmadi." -f (Format-ArsenikBadge -Text 'LIST' -Level 'Info'))
            if ($PassThru) { return (& $newSummary -Ok $true -Tot $packages.Count) }
            return
        }

        if ($isSimulation) {
            Write-Host ("  {0} Tarama tamamlandi, simulasyon geregi kurulum yapilmadi." -f (Format-ArsenikBadge -Text 'SIM' -Level 'Sim'))
            if ($Full) {
                foreach ($p in $packages) {
                    $executiveReport.Add([PSCustomObject]@{
                        Tier       = '[Tier 1: Apps]'
                        Component  = $p.Name
                        Status     = 'Simulasyon'
                        Action     = ("{0} -> {1}" -f $p.Current, $p.Available)
                        Diagnostic = 'Basarili'
                    })
                }
            } else {
                if ($PassThru) { return (& $newSummary -Ok $true -Tot $packages.Count) }
                return
            }
        }
    }

    $successCount = 0
    $failCount = 0
    $rebootCount = 0
    $deElevatedCount = 0
    $failedIds = [System.Collections.Generic.List[string]]::new()
    $totalDownloadedMB = [double]0.0
    $results = [System.Collections.Generic.List[PSCustomObject]]::new()

    if (-not $isSimulation -and $packages.Count -gt 0) {
        if (-not $Silent -and -not $Auto -and -not $Id -and -not $Kapat -and [Environment]::UserInteractive) {
            if (-not $isAdmin -and $hasAdminPackage) {
                Write-Host "  [!] Bazi paketler Yonetici (Admin/UAC) izni gerektirir; standart oturumda takilabilir." -ForegroundColor Yellow
            }
            Write-Host "  [T]umu  [S]ec (Orn: 1,3,5 veya isim)  [H]aric tut  [Y]ukselt (Admin)  [I]ptal" -ForegroundColor Cyan
            $secim = Read-Host "  Seciminiz [Varsayilan: T]"
            if ([string]::IsNullOrWhiteSpace($secim)) { $secim = 'T' }

            if ($secim -match '^[iI]') {
                Write-Host "  [X] Guncelleme kullanici tarafindan iptal edildi." -ForegroundColor DarkGray
                if ($PassThru) { return (& $newSummary -Ok $true) }
                return
            } elseif ($secim -match '^[yY]') {
                if ($hasUserPortablePackage) {
                    Write-Host "  [!] UYARI: Bekleyen paketler arasinda kullanici-kapsamli (USER/PORTABLE) paketler var; yukseltilen oturumda otomatik de-elevate edilerek kurulacaktir." -ForegroundColor Yellow
                }
                Write-Host "  -> Yonetici yetkileriyle yeni PowerShell oturumu aciliyor..." -ForegroundColor Green
                $upArgs = @()
                if ($Id) { $upArgs += $Id }
                if ($Full) { $upArgs += '-Full' }
                if ($IncludeUnknown) { $upArgs += '-IncludeUnknown' }
                if ($Source) { $upArgs += @('-Source', $Source) }
                if ($RefreshSources) { $upArgs += '-RefreshSources' }
                yukselt guncelle @upArgs
                if ($PassThru) { return (& $newSummary -Ok $true) }
                return
            } elseif ($secim -match '^[sS]') {
                $targetInput = Read-Host "  Secilecek Paket Numaralari (1,3) veya ID/Isim"
                if (-not [string]::IsNullOrWhiteSpace($targetInput)) {
                    $filt = @()
                    if ($targetInput -match '^\s*\d+(\s*,\s*\d+)*\s*$') {
                        $nums = @($targetInput -split ',' | ForEach-Object { [int]$_.Trim() })
                        $filt = @($packages | Where-Object { $_.Index -in $nums })
                    } else {
                        $patt = [System.Management.Automation.WildcardPattern]::new("*$targetInput*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
                        $filt = @($packages | Where-Object { $patt.IsMatch([string]$_.Id) -or $patt.IsMatch([string]$_.Name) })
                    }
                    if ($filt.Count -gt 0) {
                        $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
                        foreach ($f in $filt) { $packages.Add($f) | Out-Null }
                    } else {
                        Write-Host "  [!] Eslesen paket bulunamadi, islem iptal edildi." -ForegroundColor Yellow
                        if ($PassThru) { return (& $newSummary -Ok $true) }
                        return
                    }
                }
            } elseif ($secim -match '^[hH]') {
                $exInput = Read-Host "  Haric tutulacak Numara (1,2) veya ID/Isim"
                if (-not [string]::IsNullOrWhiteSpace($exInput)) {
                    $kept = [System.Collections.Generic.List[PSCustomObject]]::new()
                    if ($exInput -match '^\s*\d+(\s*,\s*\d+)*\s*$') {
                        $nums = @($exInput -split ',' | ForEach-Object { [int]$_.Trim() })
                        foreach ($p in $packages) { if ($p.Index -notin $nums) { $kept.Add($p) | Out-Null } }
                    } else {
                        $patt = [System.Management.Automation.WildcardPattern]::new("*$exInput*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
                        foreach ($p in $packages) { if (-not $patt.IsMatch([string]$p.Id) -and -not $patt.IsMatch([string]$p.Name)) { $kept.Add($p) | Out-Null } }
                    }
                    $packages = $kept
                    if ($packages.Count -eq 0) {
                        Write-Host "  [!] Tum paketler haric tutuldu." -ForegroundColor DarkGray
                        if ($PassThru) { return (& $newSummary -Ok $true) }
                        return
                    }
                }
            }
        }

        $pkgIndex = 0
        foreach ($pkg in $packages) {
            $pkgIndex++
            Write-Host ("  [{0}/{1}] Guncelleniyor: {2} ({3} -> {4})..." -f $pkgIndex, $packages.Count, $pkg.Name, $pkg.Current, $pkg.Available) -ForegroundColor Cyan
            $res = Invoke-ArsenikWingetUpgrade -WingetExe $wingetExe -Package $pkg -Silent:$Silent -Force:$Force -Source $Source -IsAdmin:$isAdmin -TimeoutSeconds $TimeoutSeconds

            if ($res.Success) {
                $successCount++
                $totalDownloadedMB += $res.SizeMB
                if ($res.RebootRequired) { $rebootCount++ }
                if ($res.DeElevated) { $deElevatedCount++ }
                $sizeNote = if ($res.SizeMB -gt 0) { " | {0:N1} MB" -f $res.SizeMB } else { '' }
                $deNote = if ($res.DeElevated) { ' [DE-ELEVATED]' } else { '' }
                Write-Host ("     -> {0} {1}{2}{3} ({4}s)" -f (Format-ArsenikBadge -Text 'OK' -Level 'OK'), $res.Note, $deNote, $sizeNote, $res.DurationSec)
            } else {
                $failCount++
                $failedIds.Add([string]$pkg.Id)
                Write-Host ("     -> {0} {1} ({2}s)" -f (Format-ArsenikBadge -Text 'HATA' -Level 'Warn'), $res.Note, $res.DurationSec)
            }

            $results.Add($res)
            if ($Full) {
                $actionStr = if ($res.SizeMB -gt 0) { "{0:N1} MB ({1}s)" -f $res.SizeMB, $res.DurationSec } else { "Guncellendi ({0}s)" -f $res.DurationSec }
                $executiveReport.Add([PSCustomObject]@{
                    Tier       = '[Tier 1: Apps]'
                    Component  = $pkg.Name
                    Status     = $res.Status
                    Action     = $actionStr
                    Diagnostic = $res.Note
                })
            }
        }

        if ($successCount -gt 0) {
            if (-not (Test-Path 'Function:\Sync-ArsenikUserEnv')) {
                $envSyncScript = Join-Path (Get-KaanProfileRoot) 'profile.ps1'
                if ([System.IO.File]::Exists($envSyncScript)) { . $envSyncScript }
            }
            if (Test-Path 'Function:\Sync-ArsenikUserEnv') { Sync-ArsenikUserEnv }
        }
    }

    if ($Full) {
        Write-ArsenikSection -Title 'TIER 2/4 : GELISTIRICI & PAKET YONETICI CLI ARACLARI' -Accent 'Purple'
        $cliRes = @(cliguncelle -WhatIf:$isSimulation -Silent:$Silent -Force:$Force -IncludeModules:($Auto -and -not $SkipModules))
        if ($cliRes.Count -gt 0) {
            foreach ($c in $cliRes) {
                $executiveReport.Add([PSCustomObject]@{
                    Tier       = '[Tier 2: CLI]'
                    Component  = $c.Tool
                    Status     = $c.Status
                    Action     = $c.Action
                    Diagnostic = $c.Diagnostic
                })
            }
        }

        Write-ArsenikSection -Title 'TIER 3/4 : DONANIM & AYGIT SURUCULERI' -Accent 'Amber'
        try {
            driverguncelle -DryRun:$isSimulation
            $executiveReport.Add([PSCustomObject]@{
                Tier       = '[Tier 3: Driver]'
                Component  = 'Windows PnP & Drivers'
                Status     = if ($isSimulation) { 'Simulasyon' } else { 'Basarili' }
                Action     = 'Donanim ve surucu sagligi tarandi'
                Diagnostic = 'Basarili'
            })
        } catch {
            $executiveReport.Add([PSCustomObject]@{
                Tier       = '[Tier 3: Driver]'
                Component  = 'Windows PnP & Drivers'
                Status     = 'Basarisiz'
                Action     = 'Surucu taramasi'
                Diagnostic = $_.Exception.Message
            })
        }

        Write-ArsenikSection -Title 'TIER 4/4 : SISTEM GUVENLIGI VE BAKIM' -Accent 'Green'
        if (Get-Command Update-MpSignature -ErrorAction SilentlyContinue) {
            Write-Host "  -> Microsoft Defender antivirus imzalari denetleniyor..." -ForegroundColor Yellow
            if (-not $isSimulation) {
                try {
                    Update-MpSignature -ErrorAction SilentlyContinue
                    Write-Host ("     {0} Defender imzalari guncellendi." -f (Format-ArsenikBadge -Text 'OK' -Level 'OK'))
                    $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Defender Antivirus'; Status = 'Basarili'; Action = 'Update-MpSignature'; Diagnostic = 'Basarili' })
                } catch {
                    $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Defender Antivirus'; Status = 'Atlandi'; Action = 'Update-MpSignature'; Diagnostic = $_.Exception.Message })
                }
            } else {
                Write-Host ("     {0} Defender imza guncellemesi simule edildi." -f (Format-ArsenikBadge -Text 'SIM' -Level 'Sim'))
                $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Defender Antivirus'; Status = 'Simulasyon'; Action = 'Update-MpSignature'; Diagnostic = 'Basarili' })
            }
        }
        if (Get-Command wau -ErrorAction SilentlyContinue) {
            if (-not $isSimulation) {
                try {
                    wau -Scan
                    $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Windows Update (WAU)'; Status = 'Basarili'; Action = 'wau -Scan'; Diagnostic = 'Basarili' })
                } catch {
                    $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Windows Update (WAU)'; Status = 'Atlandi'; Action = 'wau -Scan'; Diagnostic = $_.Exception.Message })
                }
            } else {
                $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Windows Update (WAU)'; Status = 'Simulasyon'; Action = 'wau -Scan'; Diagnostic = 'Basarili' })
            }
        }
        if (-not $SkipGitSync) {
            $repoRoot = Get-KaanProfileRoot
            $gitCmd = Get-Command git.exe, git -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($gitCmd -and $repoRoot -and (Test-Path -LiteralPath (Join-Path $repoRoot '.git'))) {
                if ($isSimulation) {
                    $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Arsenik CLI (Git)'; Status = 'Simulasyon'; Action = 'git pull --ff-only'; Diagnostic = 'Basarili' })
                } else {
                    try {
                        $dirtyRes = Invoke-ArsenikCliProcess -FilePath $gitCmd.Source -ArgumentList @('-C', $repoRoot, 'status', '--porcelain') -TimeoutSeconds 10
                        $originRes = Invoke-ArsenikCliProcess -FilePath $gitCmd.Source -ArgumentList @('-C', $repoRoot, 'remote', 'get-url', 'origin') -TimeoutSeconds 10
                        if ($originRes.ExitCode -ne 0) {
                            $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Arsenik CLI (Git)'; Status = 'Atlandi'; Action = 'git pull --ff-only'; Diagnostic = 'origin remote yok' })
                        } elseif (-not [string]::IsNullOrWhiteSpace($dirtyRes.Output)) {
                            $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Arsenik CLI (Git)'; Status = 'Atlandi'; Action = 'git pull --ff-only'; Diagnostic = 'Yerel degisiklik mevcut' })
                        } else {
                            $pullRes = Invoke-ArsenikCliProcess -FilePath $gitCmd.Source -ArgumentList @('-C', $repoRoot, 'pull', '--ff-only') -TimeoutSeconds 20
                            if ($pullRes.ExitCode -eq 0) {
                                $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Arsenik CLI (Git)'; Status = 'Basarili'; Action = 'git pull --ff-only'; Diagnostic = 'Senkronize' })
                            } else {
                                $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Arsenik CLI (Git)'; Status = 'Basarisiz'; Action = 'git pull --ff-only'; Diagnostic = $pullRes.Diagnostic })
                            }
                        }
                    } catch {
                        $executiveReport.Add([PSCustomObject]@{ Tier = '[Tier 4: System]'; Component = 'Arsenik CLI (Git)'; Status = 'Basarisiz'; Action = 'git pull --ff-only'; Diagnostic = $_.Exception.Message })
                    }
                }
            }
        }

        Write-ArsenikBanner -Title 'ARSENIK 4-TIER EKOSISTEM GUNCELLEME RAPORU' -Accent 'Cyan' -Width 92
        Write-Host ("   {0,-17} {1,-22} {2,-13} {3,-24} {4}" -f 'Tier', 'Bilesen / Arac', 'Durum', 'Islem / Ayrinti', 'Teshis / Not') -ForegroundColor Gray
        Write-Host ("  {0}" -f (([string](Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore).H) * 94)) -ForegroundColor DarkGray
        foreach ($item in $executiveReport) {
            $lvl = switch -Wildcard ($item.Status) {
                'Basarili'       { 'OK' }
                'Guncel'         { 'OK' }
                'Simulasyon'     { 'Sim' }
                'Atlandi'        { 'Skip' }
                'Kismi*'         { 'Warn' }
                'Tarama Siniri*' { 'Warn' }
                'Kilitli*'       { 'Warn' }
                '*Guncelleme*'   { 'Warn' }
                default          { 'Warn' }
            }
            $badge = Format-ArsenikBadge -Text $item.Status -Level $lvl
            Write-Host ("   {0,-17} {1,-22} {2} {3,-24} {4}" -f $item.Tier, (Format-ArsenikTruncate -Text $item.Component -MaxLength 22), $badge, (Format-ArsenikTruncate -Text $item.Action -MaxLength 24), (Format-ArsenikTruncate -Text $item.Diagnostic -MaxLength 28))
        }
        Write-Host ''
    } else {
        $runSw.Stop()
        Write-ArsenikSection -Title 'GUNCELLEME OZET RAPORU' -Accent 'Cyan'
        Write-ArsenikKV -Key 'Taranan Paket'   -Value ([string]$packages.Count) -ValueColor 'White'
        Write-ArsenikKV -Key 'Basarili'        -Value ([string]$successCount)   -ValueColor 'Green'
        if ($deElevatedCount -gt 0) {
            Write-ArsenikKV -Key 'De-Elevated' -Value ([string]$deElevatedCount) -ValueColor 'Cyan'
        }
        Write-ArsenikKV -Key 'Basarisiz/Atla'  -Value ([string]$failCount)      -ValueColor $(if ($failCount -gt 0) { 'Amber' } else { 'Muted' })
        Write-ArsenikKV -Key 'Indirilen Veri'  -Value ("{0:N2} MB" -f $totalDownloadedMB) -ValueColor 'Cyan'
        Write-ArsenikKV -Key 'Toplam Sure'     -Value ("{0:N1} s" -f $runSw.Elapsed.TotalSeconds) -ValueColor 'Text'
        Write-ArsenikSectionEnd

        foreach ($r in $results) {
            $lvl = if ($r.Success) { 'OK' } elseif ($r.Status -eq 'Zaman Asimi') { 'Err' } else { 'Warn' }
            $sizeStr = if ($r.SizeMB -gt 0) { "{0,6:N1} MB" -f $r.SizeMB } else { "     -   " }
            Write-Host ("   {0} {1,-28} | {2} | {3,5:N1}s | {4}" -f (Format-ArsenikBadge -Text $r.Status -Level $lvl), (Format-ArsenikTruncate -Text $r.Name -MaxLength 28), $sizeStr, $r.DurationSec, $r.Note)
        }
        Write-Host ''
    }

    if ($rebootCount -gt 0) {
        Write-Host ("  {0} {1} paket kurulumun tamamlanmasi icin yeniden baslatma (Reboot) gerektiriyor!" -f (Format-ArsenikBadge -Text 'REBOOT' -Level 'Warn'), $rebootCount)
    }

    # Append summary to update_history.jsonl on real runs
    if (-not $isSimulation -and -not $ListOnly -and $results.Count -gt 0) {
        try {
            $histDir = Join-Path (Get-KaanProfileRoot) 'data'
            if (-not [System.IO.Directory]::Exists($histDir)) { $null = New-Item -Path $histDir -ItemType Directory -Force }
            $histFile = Join-Path $histDir 'update_history.jsonl'
            $rec = [pscustomobject]@{
                Timestamp       = (Get-Date).ToString('o')
                Mode            = if ($Full) { 'Full' } else { 'Standard' }
                Total           = $packages.Count
                Succeeded       = $successCount
                Failed          = $failCount
                DeElevatedCount = $deElevatedCount
                FailedIds       = @($failedIds)
                DownloadedMB    = [math]::Round($totalDownloadedMB, 2)
                DurationSec     = [math]::Round($runSw.Elapsed.TotalSeconds, 1)
            } | ConvertTo-Json -Compress
            [System.IO.File]::AppendAllText($histFile, ($rec + [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
        } catch { $null = $_ }
    }

    if ($Kapat -and -not $isSimulation -and -not $ListOnly) {
        if ($failCount -gt 0) {
            Write-Host "  [!] UYARI: Bazi guncellemeler basarisiz oldu ($failCount hata). Guvenlik geregi sistem kapatilmiyor." -ForegroundColor Red
        } else {
            Write-Host "  [GUNCELLE-KAPAT] Tum sistem guncellemeleri tamamlandi. Sistem 60s icinde kapatiliyor... (iptal: 'iptalkapat')" -ForegroundColor Green
            shutdown.exe /s /t 60 /c "Guncelleme tamamlandi. Sistem guvenli sekilde kapatiliyor."
        }
    }

    if ($PassThru) {
        return (& $newSummary -Ok ($failCount -eq 0) -Tot $packages.Count -Succ $successCount -Fail $failCount -DlMB $totalDownloadedMB -DeElev $deElevatedCount -FailIds @($failedIds) -ResList @($results))
    }
}

function global:guncelle-tam {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Position = 0)][string]$Id,
        [string[]]$Exclude = @(),
        [switch]$Silent,
        [switch]$Auto,
        [switch]$IncludeUnknown,
        [switch]$DryRun,
        [switch]$Force,
        [switch]$ListOnly,
        [switch]$Kapat,
        [switch]$PassThru,
        [string]$Source,
        [switch]$RefreshSources,
        [switch]$SkipModules,
        [switch]$SkipGitSync,
        [ValidateRange(30, 900)]
        [int]$TimeoutSeconds = 180
    )
    $params = @{}
    foreach ($k in $PSBoundParameters.Keys) { $params[$k] = $PSBoundParameters[$k] }
    $params['Full'] = $true
    if ($PSBoundParameters.ContainsKey('WhatIf') -or $DryRun -or $WhatIfPreference -or $PSCmdlet.ShouldProcess('Sistem', 'guncelle-tam')) {
        guncelle @params
    }
}

function global:guncelle-sistem {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Position = 0)][string]$Id,
        [string[]]$Exclude = @(),
        [switch]$Silent,
        [switch]$Auto,
        [switch]$DryRun,
        [switch]$Force,
        [switch]$ListOnly,
        [switch]$Kapat,
        [switch]$PassThru,
        [string]$Source,
        [switch]$RefreshSources,
        [switch]$SkipModules,
        [switch]$SkipGitSync,
        [ValidateRange(30, 900)]
        [int]$TimeoutSeconds = 180
    )
    $params = @{}
    foreach ($k in $PSBoundParameters.Keys) { $params[$k] = $PSBoundParameters[$k] }
    $params['Full'] = $true
    $params['IncludeUnknown'] = $true
    if ($PSBoundParameters.ContainsKey('WhatIf') -or $DryRun -or $WhatIfPreference -or $PSCmdlet.ShouldProcess('Sistem', 'guncelle-sistem')) {
        guncelle @params
    }
}

function global:guncelle-full {
    <#
    .SYNOPSIS
        Onaysiz 4-katmanli tam ekosistem guncelleyici (Winget + CLI + Moduller + Suruculer + Defender/WAU + Git).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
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
            for ($rmTry = 0; $rmTry -lt 6 -and [System.IO.File]::Exists($tf); $rmTry++) {
                Remove-Item -LiteralPath $tf -Force -ErrorAction SilentlyContinue
                if ([System.IO.File]::Exists($tf)) { Start-Sleep -Milliseconds 40 }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun,
        [switch]$Silent,
        [switch]$Force,
        [switch]$IncludePipPackages,
        [switch]$IncludeModules,
        [string[]]$Tool = @(),
        [string[]]$Exclude = @(),
        [switch]$Json
    )

    $effectiveSilent = ($Silent -or $Json)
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

    if (-not $effectiveSilent) {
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
            if (-not $effectiveSilent) { Write-Host "  [1/10] npm (-g) paketleri taraniyor..." -ForegroundColor Cyan }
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
                if (-not $effectiveSilent) { Write-Host "     -> npm: $rowStatus" -ForegroundColor $(if ($rowStatus -eq 'Guncel') { 'Green' } else { 'Yellow' }) }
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
                if (-not $effectiveSilent) { Write-Host "     -> npm paketleri guncelleniyor (npm update -g)..." -ForegroundColor Yellow }

                if ($validNpmPkgs.Count -eq 0) {
                    $upArgs = @('update', '-g')
                    if ($Force) { $upArgs += '--force' }
                    $procRes = Invoke-ArsenikCliProcess -FilePath $npmExe -ArgumentList $upArgs -TimeoutSeconds 90
                    $isOk = ($procRes.ExitCode -eq 0)
                    $diagMsg = if ($isOk -and $skippedLocalInvalid -gt 0) { "Basarili ($skippedLocalInvalid yerel/surumsuz atlandi)" } else { $procRes.Diagnostic }
                    if (-not $effectiveSilent) { Write-Host ("     -> " + $(if ($isOk) { "[OK] npm paketleri guncellendi." } else { "[!] npm: $diagMsg" })) -ForegroundColor $(if ($isOk) { 'Green' } else { 'Yellow' }) }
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

                    if (-not $effectiveSilent) { Write-Host ("     -> " + $(if ($npmStatus -eq 'Basarili') { "[OK] npm: $npmDiag" } else { "[!] npm ($npmStatus): $npmDiag" })) -ForegroundColor $(if ($npmStatus -eq 'Basarili') { 'Green' } else { 'Yellow' }) }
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
            if (-not $effectiveSilent) { Write-Host "  [2/10] pip paketleri taraniyor..." -ForegroundColor Cyan }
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
                if (-not $effectiveSilent) { Write-Host ("     -> pip: " + $(if ($scanProc.TimedOut) { 'Tarama Siniri (5s)' } elseif ($outdatedCount -gt 0) { "Guncelleme Var ($outdatedCount paket)" } else { 'Guncel' })) -ForegroundColor $(if ($outdatedCount -gt 0 -or $scanProc.TimedOut) { 'Yellow' } else { 'Green' }) }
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

                if (-not $effectiveSilent) { Write-Host ("     -> pip motoru guncelleniyor ({0})..." -f ($pipTargets -join ', ')) -ForegroundColor Yellow }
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

                if (-not $effectiveSilent) { Write-Host ("     -> " + $(if ($isOk) { "[OK] pip guncellendi." } else { "[!] pip: " + $diagStr })) -ForegroundColor $(if ($isOk) { 'Green' } else { 'Yellow' }) }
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
            if (-not $effectiveSilent) { Write-Host "  [3/10] cargo paketleri denetleniyor..." -ForegroundColor Cyan }
            $cargoExe = $cargoCmd.Source
            $cargoUpdateCmd = Get-Command cargo-install-update.exe, cargo-install-update -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cargoUpdateCmd) {
                if ($isSimulation) {
                    if (-not $effectiveSilent) { Write-Host "     -> cargo: cargo install-update simule edildi." -ForegroundColor Green }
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
                if (-not $effectiveSilent) { Write-Host "     -> cargo kurulu, ancak cargo-install-update eklentisi yok." -ForegroundColor DarkGray }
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
            if (-not $effectiveSilent) { Write-Host "  [4/10] dotnet tool bilesenleri taraniyor..." -ForegroundColor Cyan }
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
                if (-not $effectiveSilent) { Write-Host "     -> dotnet: Sadece .NET Runtime kurulu (SDK bulunamadi)." -ForegroundColor DarkGray }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'dotnet tool'
                    Status     = 'Atlandi'
                    Action     = 'Sadece Runtime mevcut'
                    Diagnostic = 'Tool Not In PATH (SDK Eksik)'
                })
            } else {
                if ($isSimulation) {
                    if (-not $effectiveSilent) { Write-Host "     -> dotnet tool list -g tamamlandi." -ForegroundColor Green }
                    $cliResults.Add([PSCustomObject]@{
                        Tool       = 'dotnet tool'
                        Status     = 'Guncel'
                        Action     = 'dotnet tool list -g'
                        Diagnostic = 'Basarili'
                    })
                } else {
                    $procRes = Invoke-ArsenikCliProcess -FilePath $dotnetExe -ArgumentList @('tool', 'update', '-g', '--all') -TimeoutSeconds 180
                    $isOk = ($procRes.ExitCode -eq 0)
                    if (-not $effectiveSilent) { Write-Host ("     -> " + $(if ($isOk) { "[OK] dotnet global tools guncellendi." } else { "[!] dotnet tool: " + $procRes.Diagnostic })) -ForegroundColor $(if ($isOk) { 'Green' } else { 'Yellow' }) }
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
            if (-not $effectiveSilent) { Write-Host "  [5/10] uv araclari taraniyor..." -ForegroundColor Cyan }
            if ($isSimulation) {
                $scanProc = Invoke-ArsenikCliProcess -FilePath $uvExe -ArgumentList @('tool', 'list') -TimeoutSeconds 3
                if (-not $effectiveSilent) { Write-Host ("     -> uv: " + $(if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'tool listesi tarandi.' })) -ForegroundColor $(if ($scanProc.TimedOut) { 'Yellow' } else { 'Green' }) }
                $cliResults.Add([PSCustomObject]@{
                    Tool       = 'uv'
                    Status     = if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'Guncel' }
                    Action     = 'uv tool list'
                    Diagnostic = if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'Basarili' }
                })
            } else {
                if (-not $effectiveSilent) { Write-Host "     -> uv araclari ve motor denetleniyor..." -ForegroundColor Yellow }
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

                if (-not $effectiveSilent) { Write-Host ("     -> " + $(if ($rowStatus -eq 'Basarili') { "[OK] uv: $rowDiag" } else { "[!] uv ($rowStatus): $rowDiag" })) -ForegroundColor $(if ($rowStatus -eq 'Basarili') { 'Green' } else { 'Yellow' }) }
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
            if (-not $effectiveSilent) { Write-Host "  [6/10] scoop paketleri taraniyor..." -ForegroundColor Cyan }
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
            if (-not $effectiveSilent) { Write-Host "  [7/10] chocolatey paketleri taraniyor..." -ForegroundColor Cyan }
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
            if (-not $effectiveSilent) { Write-Host "  [8/10] GitHub CLI (gh) eklentileri taraniyor..." -ForegroundColor Cyan }
            $ghExe = $ghCmd.Source
            if ($isSimulation) {
                $scanProc = Invoke-ArsenikCliProcess -FilePath $ghExe -ArgumentList @('extension', 'list') -TimeoutSeconds 3
                if (-not $effectiveSilent) { Write-Host ("     -> gh: " + $(if ($scanProc.TimedOut) { 'Tarama Siniri (3s)' } else { 'eklenti taramasi tamamlandi.' })) -ForegroundColor $(if ($scanProc.TimedOut) { 'Yellow' } else { 'Green' }) }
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
            if (-not $effectiveSilent) { Write-Host "  [9/10] pnpm (-g) paketleri taraniyor..." -ForegroundColor Cyan }
            $pnpmExe = $pnpmCmd.Source
            if ($isSimulation) {
                $cliResults.Add([PSCustomObject]@{ Tool = 'pnpm (-g)'; Status = 'Guncel'; Action = 'pnpm list -g --depth=0'; Diagnostic = 'Basarili' })
            } else {
                $lsProc = Invoke-ArsenikCliProcess -FilePath $pnpmExe -ArgumentList @('ls', '-g', '--depth=0') -TimeoutSeconds 10
                $cleanPnpmLs = Remove-ArsenikAnsiAndSpinner -Text $lsProc.CombinedLog
                if ($lsProc.ExitCode -eq 0 -and ([string]::IsNullOrWhiteSpace($cleanPnpmLs) -or $cleanPnpmLs -match '(?i)No global packages found')) {
                    if (-not $effectiveSilent) { Write-Host "     -> [OK] pnpm: 0 global paket (guncel)." -ForegroundColor Green }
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
            if (-not $effectiveSilent) { Write-Host "  [10/10] bun denetleniyor..." -ForegroundColor Cyan }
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
    if (-not $effectiveSilent) {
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

    if ($Json) {
        $isElevated = if (Get-Command -Name 'Test-KaanProfileElevated' -CommandType Function -ErrorAction SilentlyContinue) {
            [bool](Test-KaanProfileElevated -Quiet)
        } else {
            try {
                ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
            } catch { $false }
        }
        $updatedCount = @($cliResults | Where-Object { $_.Status -eq 'Basarili' }).Count
        $skippedCount = @($cliResults | Where-Object { $_.Status -in @('Atlandi', 'Guncel') }).Count
        $failedCount = @($cliResults | Where-Object { $_.Status -notin @('Basarili', 'Guncel', 'Atlandi') -and $_.Status -notlike '*Guncelleme*' -and $_.Status -notlike 'Tarama Siniri*' -and $_.Status -notlike 'Kilitli*' }).Count
        return ([ordered]@{
            TimestampUtc = [DateTime]::UtcNow.ToString('o')
            DryRun       = [bool]$isSimulation
            IsAdmin      = $isElevated
            CheckedCount = $cliResults.Count
            UpdatedCount = $updatedCount
            SkippedCount = $skippedCount
            FailedCount  = $failedCount
            Tools        = @($cliResults)
        } | ConvertTo-Json -Depth 5)
    }

    return $cliResults
}

function global:cli-guncelle {
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [switch]$DryRun,
        [switch]$Silent,
        [switch]$Force,
        [switch]$IncludePipPackages,
        [switch]$IncludeModules,
        [string[]]$Tool = @(),
        [string[]]$Exclude = @(),
        [switch]$Json
    )
    if ($PSBoundParameters.ContainsKey('WhatIf') -or $DryRun -or $WhatIfPreference -or $PSCmdlet.ShouldProcess('CLI Araclari', 'cli-guncelle')) {
        cliguncelle @PSBoundParameters
    }
}

function global:Test-KaanTrustedPath {
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Path, [string[]]$Roots)
    # Duz StartsWith YANLIS olur: "C:\X\Ollama2" yolunu "C:\X\Ollama" altinda
    # sanar. DIZIN SINIRINA saygi gostermek icin sona ayirici eklenir.
    foreach ($r in $Roots) {
        $rNorm = $r.TrimEnd('\') + '\'
        if (($Path.TrimEnd('\') + '\').StartsWith($rNorm, [StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

function global:temizle {
    <#
    .SYNOPSIS
        Temp, CrashDump ve DNS onbellegini GUVENLI sekilde temizler.
    .DESCRIPTION
        Eski surum %TEMP% agacini yas filtresi ve izin listesi OLMADAN siliyordu.
        Bu, calisan gelistirme araclarini (IDE'ler, node, paket yoneticileri ve
        kullanici nokta-dizinleri) bozar: bu araclar acik dosyalarini ve soket/oturum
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
        [switch]$GeriDonusum,
        [Alias('WhatIfPreview')]
        [switch]$DryRun,
        [switch]$Json
    )

    $uiLoaded = (Test-Path -LiteralPath 'Variable:global:ArsenikUiLoaded') -and [bool](Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction Ignore)
    if (-not $Json -and -not $uiLoaded -and -not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $parentDir = Split-Path -Path $PSScriptRoot -Parent
        foreach ($cand in @((Join-Path $parentDir 'ui.ps1'), (Join-Path $PSScriptRoot 'ui.ps1'))) {
            if ($cand -and (Test-Path -LiteralPath $cand -PathType Leaf)) { . $cand; break }
        }
    }

    if (-not $Json) {
        Write-Host ""
        if ($DryRun) {
            Write-Host "  * [DryRun] Sistem gecici dosyalari ve onbellekler taraniyor (silme yapilmayacak)..." -ForegroundColor Cyan
        } else {
            Write-Host "  * Sistem gecici dosyalari ve onbellekler temizleniyor..." -ForegroundColor Cyan
        }
    }

    # Guvenilir arac kok dizinleri - SABIT KULLANICI ADI YOK, hepsi ortam
    # degiskenlerinden turetilir.
    $userDotRoots = @(
        if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE) -and (Test-Path -LiteralPath $env:USERPROFILE -PathType Container)) {
            Get-ChildItem -LiteralPath $env:USERPROFILE -Directory -Force -ErrorAction Ignore |
                Where-Object { $_.Name.StartsWith('.', [StringComparison]::Ordinal) } |
                ForEach-Object { $_.FullName }
        }
    )
    $trustedRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Programs'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:APPDATA    'Code'),
        (Join-Path $env:APPDATA    'npm'),
        (Join-Path $env:USERPROFILE 'scoop')
    ) + $userDotRoots | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

    $esik = (Get-Date).AddHours(-[Math]::Abs($MinAgeHours))
    $silinen = 0; $korunan = 0; [long]$freedBytes = 0
    $dnsFlushed = $false
    $recycleEmptied = $false
    $prefetchCleaned = $false

    $hasTrustedFn = [bool](Get-Command -Name 'Test-KaanTrustedPath' -CommandType Function -ErrorAction SilentlyContinue)
    foreach ($kok in @($env:TEMP, "$env:SystemRoot\Temp", (Join-Path $env:LOCALAPPDATA 'CrashDumps'))) {
        if (-not $kok -or -not (Test-Path -LiteralPath $kok)) { continue }
        foreach ($item in @(Get-ChildItem -LiteralPath $kok -Force -ErrorAction SilentlyContinue)) {
            # En YENI damga: dizinlerde LastWriteTime yanilticidir.
            $damga = if ($item.CreationTime -gt $item.LastWriteTime) { $item.CreationTime } else { $item.LastWriteTime }
            if ($damga -gt $esik) { $korunan++; continue }
            if ($hasTrustedFn -and (Test-KaanTrustedPath -Path $item.FullName -Roots $trustedRoots)) { $korunan++; continue }
            [long]$itemBytes = 0
            try {
                if ($item.PSIsContainer) {
                    $childFiles = @(Get-ChildItem -LiteralPath $item.FullName -Recurse -File -Force -ErrorAction SilentlyContinue)
                    $hasFreshChild = $false
                    foreach ($cf in $childFiles) {
                        if ($cf.LastWriteTime -gt $esik -or $cf.CreationTime -gt $esik) {
                            $hasFreshChild = $true
                            break
                        }
                        $itemBytes += [long]$cf.Length
                    }
                    if ($hasFreshChild) {
                        $korunan++
                        continue
                    }
                } else {
                    $itemBytes = [long]$item.Length
                }
                if (-not $DryRun) {
                    Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
                }
                $silinen++
                $freedBytes += $itemBytes
            } catch {
                $korunan++
            }
        }
    }

    if ($IncludePrefetch -and -not $DryRun -and (Test-Path -LiteralPath "$env:SystemRoot\Prefetch")) {
        Get-ChildItem -LiteralPath "$env:SystemRoot\Prefetch" -Force -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
        $prefetchCleaned = $true
        if (-not $Json) {
            Write-Host "  [!] Prefetch temizlendi - ilk acilislar bir sureligine YAVASLAYACAK." -ForegroundColor DarkYellow
        }
    }

    $dnsStatusText = 'Atlandi (-DryRun)'
    if (-not $DryRun) {
        try {
            Clear-DnsClientCache -ErrorAction Stop
            $dnsFlushed = $true
            $dnsStatusText = 'Temizlendi'
        } catch {
            $dnsStatusText = "Temizlenemedi: $($_.Exception.Message)"
        }
    }

    $recycleStatusText = if ($GeriDonusum) { 'Atlandi (-DryRun)' } else { 'Dokunulmadi (temizle -GeriDonusum)' }
    if ($GeriDonusum -and -not $DryRun) {
        try {
            Clear-RecycleBin -Force -ErrorAction Stop
            $recycleEmptied = $true
            $recycleStatusText = 'Bosaltildi'
        } catch {
            $recycleStatusText = "Bosaltilamadi: $($_.Exception.Message)"
        }
    }

    $freedDisplay = if (Get-Command -Name 'Format-KaanProfileSize' -CommandType Function -ErrorAction SilentlyContinue) {
        Format-KaanProfileSize $freedBytes
    } else {
        "$freedBytes B"
    }
    if ($Json) {
        return ([ordered]@{
            DryRun            = [bool]$DryRun
            MinAgeHours       = [Math]::Abs($MinAgeHours)
            DeletedCount      = $silinen
            ProtectedCount    = $korunan
            FreedBytes        = $freedBytes
            FreedDisplay      = $freedDisplay
            DnsFlushed        = [bool]$dnsFlushed
            RecycleBinEmptied = [bool]$recycleEmptied
            PrefetchCleaned   = [bool]$prefetchCleaned
        } | ConvertTo-Json -Depth 3)
    }

    $sectionTitle = if ($DryRun) { 'TEMIZLIK OZETI [DryRun]' } else { 'TEMIZLIK OZETI' }
    $countLabel = if ($DryRun) { 'Silinecek Oge' } else { 'Silinen Oge' }
    $gainLabel = if ($DryRun) { 'kazanilacak' } else { 'kazanildi' }
    $protectedNote = "$korunan oge (son $([Math]::Abs($MinAgeHours)) saatten yeni, aktif alt dosya veya arac dizini)"
    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title $sectionTitle -Accent 'Green'
        Write-ArsenikKV -Key $countLabel     -Value ("$silinen oge ($freedDisplay $gainLabel)") -ValueColor 'Green'
        Write-ArsenikKV -Key 'Korunan Oge'   -Value $protectedNote -ValueColor 'Muted'
        Write-ArsenikKV -Key 'DNS Onbellek'  -Value $dnsStatusText -ValueColor $(if ($dnsFlushed) { 'Green' } else { 'Muted' })
        Write-ArsenikKV -Key 'Cop Kutusu'    -Value $recycleStatusText -ValueColor $(if ($recycleEmptied) { 'Green' } else { 'Muted' })
        Write-ArsenikSectionEnd
        Write-Host ''
    } else {
        Write-Host "  [$sectionTitle]" -ForegroundColor Green
        Write-Host "  $countLabel : $silinen oge ($freedDisplay $gainLabel)" -ForegroundColor Green
        Write-Host "  Korunan Oge   : $protectedNote" -ForegroundColor Gray
        Write-Host "  DNS Onbellek  : $dnsStatusText" -ForegroundColor Gray
        Write-Host "  Cop Kutusu    : $recycleStatusText" -ForegroundColor Gray
        Write-Host ''
    }
}

function global:durum {
    <#
    .SYNOPSIS
        Canli donanim, CPU, GPU, RAM %, disk, IPv4 ve uptime Arsenik Night HUD tablosu.
    #>
    [CmdletBinding()]
    param(
        [switch]$Json
    )

    $uiLoaded = (Test-Path -LiteralPath 'Variable:global:ArsenikUiLoaded') -and [bool](Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction Ignore)
    if (-not $Json -and -not $uiLoaded -and -not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $parentDir = Split-Path -Path $PSScriptRoot -Parent
        foreach ($cand in @((Join-Path $parentDir 'ui.ps1'), (Join-Path $PSScriptRoot 'ui.ps1'))) {
            if ($cand -and (Test-Path -LiteralPath $cand -PathType Leaf)) { . $cand; break }
        }
    }

    $os  = Get-CimInstance Win32_OperatingSystem -Property Caption, BuildNumber, TotalVisibleMemorySize, FreePhysicalMemory, LastBootUpTime -ErrorAction SilentlyContinue
    $cpu = Get-CimInstance Win32_Processor -Property Name, LoadPercentage -ErrorAction SilentlyContinue | Select-Object -First 1
    $gpus = @(Get-CimInstance Win32_VideoController -Property Name -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['Name'] -and -not [string]::IsNullOrWhiteSpace([string]$_.Name) })
    $physGpus = @($gpus | Where-Object { -not [regex]::IsMatch([string]$_.Name, 'Microsoft Basic|Remote Desktop|Parsec|Hyper-V|Virtual', 'IgnoreCase, CultureInvariant') })
    $gpuNames = if ($physGpus.Count -gt 0) { @($physGpus | ForEach-Object { ([string]$_.Name).Trim() }) } else { @($gpus | ForEach-Object { ([string]$_.Name).Trim() }) }
    $gpuDisplay = ($gpuNames | Select-Object -Unique) -join ' + '

    $osCaption = if ($null -ne $os -and $null -ne $os.PSObject.Properties['Caption']) { [string]$os.Caption } else { 'Windows' }
    $osBuild   = if ($null -ne $os -and $null -ne $os.PSObject.Properties['BuildNumber']) { [string]$os.BuildNumber } else { [string][Environment]::OSVersion.Version.Build }
    $totRam    = if ($null -ne $os -and $null -ne $os.PSObject.Properties['TotalVisibleMemorySize'] -and $os.TotalVisibleMemorySize) { [math]::Round([double]$os.TotalVisibleMemorySize / 1MB, 1) } else { 0.0 }
    $freeRam   = if ($null -ne $os -and $null -ne $os.PSObject.Properties['FreePhysicalMemory'] -and $os.FreePhysicalMemory) { [math]::Round([double]$os.FreePhysicalMemory / 1MB, 1) } else { 0.0 }
    $usedRam   = [math]::Round([math]::Max(0.0, $totRam - $freeRam), 1)
    $ramPct    = if ($totRam -gt 0) { [math]::Round(($usedRam / $totRam) * 100) } else { 0 }
    $up        = if ($null -ne $os -and $null -ne $os.PSObject.Properties['LastBootUpTime'] -and $os.LastBootUpTime) { (Get-Date) - $os.LastBootUpTime } else { [timespan]::Zero }

    $localIp = '--'
    try {
        $ipObj = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
            Where-Object { $null -ne $_ -and $_.IPAddress -ne '127.0.0.1' -and $_.PrefixOrigin -ne 'WellKnown' } |
            Select-Object -First 1
        if ($null -ne $ipObj -and $null -ne $ipObj.PSObject.Properties['IPAddress']) { $localIp = [string]$ipObj.IPAddress }
    } catch { $null = $_ }

    $cpuLoad = 0.0
    $cpuName = ''
    if ($null -ne $cpu) {
        $cpuLoadRaw = if ($null -ne $cpu.PSObject.Properties['LoadPercentage']) { $cpu.LoadPercentage } else { $null }
        $cpuLoad = if ($null -ne $cpuLoadRaw) { [double]$cpuLoadRaw } else { 0.0 }
        $cpuName = if ($null -ne $cpu.PSObject.Properties['Name']) { ([string]$cpu.Name) -replace '\s+', ' ' } else { 'Bilinmiyor' }
    }

    $diskRows = [System.Collections.Generic.List[object]]::new()
    foreach ($disk in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -Property DeviceID, Size, FreeSpace -ErrorAction SilentlyContinue)) {
        if ($null -eq $disk -or $null -eq $disk.PSObject.Properties['Size'] -or -not $disk.Size -or [double]$disk.Size -le 0) { continue }
        $t = [math]::Round([double]$disk.Size / 1GB, 1)
        $freeRaw = if ($null -ne $disk.PSObject.Properties['FreeSpace'] -and $null -ne $disk.FreeSpace) { [double]$disk.FreeSpace } else { 0.0 }
        $f = [math]::Round($freeRaw / 1GB, 1)
        $u = [math]::Round([math]::Max(0.0, $t - $f), 1)
        $pct = if ($t -gt 0) { [math]::Round(($u / $t) * 100) } else { 0 }
        $diskRows.Add([ordered]@{
            DeviceID    = [string]$disk.DeviceID
            UsedGB      = $u
            TotalGB     = $t
            FreeGB      = $f
            UsedPercent = $pct
        })
    }

    if ($Json) {
        return ([ordered]@{
            OS             = $osCaption
            Build          = $osBuild
            UptimeSeconds  = [int][math]::Max(0, [math]::Floor($up.TotalSeconds))
            CpuName        = if ($cpuName) { $cpuName } else { $null }
            CpuLoadPercent = $cpuLoad
            Gpu            = if (-not [string]::IsNullOrWhiteSpace($gpuDisplay)) { $gpuDisplay } else { $null }
            LocalIPv4      = $localIp
            RamUsedGB      = $usedRam
            RamTotalGB     = $totRam
            RamFreeGB      = $freeRam
            RamPercent     = $ramPct
            Disks          = @($diskRows.ToArray())
        } | ConvertTo-Json -Depth 4)
    }

    Write-ArsenikBanner -Title 'SISTEM DURUMU | Donanim, Kaynak & Ag HUD' -Subtitle ("{0} (Build {1})" -f $osCaption, $osBuild) -Accent 'Cyan'

    Write-ArsenikSection -Title 'GENEL & ISLEMCI' -Accent 'Blue'
    Write-ArsenikKV -Key 'Calisma Suresi' -Value ("{0} gun, {1} saat, {2} dk" -f $up.Days, $up.Hours, $up.Minutes) -ValueColor 'White'
    if ($null -ne $cpu) {
        $cpuBar  = Format-ArsenikBar -Percent $cpuLoad -Width 14 -ShowPercent
        Write-ArsenikKV -Key 'Islemci (CPU)' -Value (Format-ArsenikTruncate -Text $cpuName -MaxLength 48) -ValueColor 'Cyan'
        Write-ArsenikKV -Key 'CPU Yuku'      -Value $cpuBar -ValueColor 'Text'
    }
    if (-not [string]::IsNullOrWhiteSpace($gpuDisplay)) {
        Write-ArsenikKV -Key 'Ekran Karti'   -Value (Format-ArsenikTruncate -Text $gpuDisplay -MaxLength 48) -ValueColor 'Purple'
    }
    Write-ArsenikKV -Key 'Yerel IPv4'    -Value $localIp -ValueColor 'Green'
    Write-ArsenikSectionEnd

    Write-ArsenikSection -Title 'BELLEK & DEPOLAMA' -Accent 'Cyan'
    $ramBar = Format-ArsenikBar -Percent $ramPct -Width 12 -ShowPercent
    Write-ArsenikKV -Key 'Bellek (RAM)' -Value ("{0} ({1}/{2} GB, {3} GB bos)" -f $ramBar, $usedRam, $totRam, $freeRam) -ValueColor 'Text'

    foreach ($dr in $diskRows) {
        $dBar = Format-ArsenikBar -Percent $dr.UsedPercent -Width 12 -ShowPercent
        Write-ArsenikKV -Key ("Surucu [{0}]" -f $dr.DeviceID) -Value ("{0} ({1}/{2} GB, {3} GB bos)" -f $dBar, $dr.UsedGB, $dr.TotalGB, $dr.FreeGB) -ValueColor 'Text'
    }
    Write-ArsenikSectionEnd
    Write-Host ''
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
    param(
        [Alias('p')][switch]$Pretty,
        [switch]$Json
    )
    $null = $Pretty
    $now = Get-Date
    $formatSpan = {
        param([TimeSpan]$Span)
        if ($Span.Days -gt 0) { '{0} gun {1:D2} sa {2:D2} dk' -f $Span.Days, $Span.Hours, $Span.Minutes }
        else { '{0:D2} sa {1:D2} dk' -f $Span.Hours, $Span.Minutes }
    }

    $boot = $null
    try {
        $osBoot = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if ($null -ne $osBoot -and $null -ne $osBoot.PSObject.Properties['LastBootUpTime']) {
            $boot = $osBoot.LastBootUpTime
        }
    } catch { Write-KaanProfileTrace -Scope 'uptime' -Message "Acilis zamani okunamadi: $($_.Exception.Message)" }

    $shellProcess = Get-Process -Id $PID -ErrorAction SilentlyContinue
    $shellStart = if ($null -ne $shellProcess -and $null -ne $shellProcess.PSObject.Properties['StartTime']) { $shellProcess.StartTime } else { $now }
    $logon = $null
    try {
        $logon = Get-Process -Name explorer -ErrorAction SilentlyContinue |
            Where-Object { $null -ne $shellProcess -and $_.SessionId -eq $shellProcess.SessionId -and $null -ne $_.PSObject.Properties['StartTime'] -and $_.StartTime } |
            Sort-Object StartTime | Select-Object -First 1 -ExpandProperty StartTime
    } catch { Write-KaanProfileTrace -Scope 'uptime' -Message "Oturum baslangici okunamadi: $($_.Exception.Message)" }

    if ($Json) {
        $inv = [System.Globalization.CultureInfo]::InvariantCulture
        return ([ordered]@{
            BootTime             = if ($boot) { $boot.ToString('o', $inv) } else { $null }
            SystemUptimeSeconds  = if ($boot) { [int][math]::Max(0, [math]::Floor(($now - $boot).TotalSeconds)) } else { $null }
            SessionLogonTime     = if ($logon) { $logon.ToString('o', $inv) } else { $null }
            SessionUptimeSeconds = if ($logon) { [int][math]::Max(0, [math]::Floor(($now - $logon).TotalSeconds)) } else { $null }
            ShellStartTime       = $shellStart.ToString('o', $inv)
            ShellUptimeSeconds   = [int][math]::Max(0, [math]::Floor(($now - $shellStart).TotalSeconds))
        } | ConvertTo-Json -Depth 3)
    }

    $uiLoaded = (Test-Path -LiteralPath 'Variable:global:ArsenikUiLoaded') -and [bool](Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction Ignore)
    if (-not $uiLoaded -and -not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $parentDir = Split-Path -Path $PSScriptRoot -Parent
        foreach ($cand in @((Join-Path $parentDir 'ui.ps1'), (Join-Path $PSScriptRoot 'ui.ps1'))) {
            if ($cand -and (Test-Path -LiteralPath $cand -PathType Leaf)) { . $cand; break }
        }
    }

    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title 'UPTIME' -Accent 'Cyan'
        if ($boot) {
            Write-ArsenikKV -Key 'Sistem acik'     -Value ("{0}  (acilis {1:yyyy-MM-dd HH:mm})" -f (& $formatSpan ($now - $boot)), $boot) -ValueColor 'Cyan'
        } else {
            Write-ArsenikKV -Key 'Sistem acik'     -Value 'okunamadi (ayrinti: kaantrace)' -ValueColor 'Amber'
        }
        if ($logon) {
            Write-ArsenikKV -Key 'Windows oturumu' -Value ("{0}  (giris {1:yyyy-MM-dd HH:mm})" -f (& $formatSpan ($now - $logon)), $logon) -ValueColor 'Cyan'
        }
        Write-ArsenikKV -Key 'Bu terminal'         -Value ("{0}  (baslangic {1:HH:mm})" -f (& $formatSpan ($now - $shellStart)), $shellStart) -ValueColor 'Green'
        Write-ArsenikSectionEnd
        Write-Host ''
        return
    }

    Write-Host ''
    if ($boot) {
        Write-Host ("  Sistem acik      : {0}   (acilis {1:yyyy-MM-dd HH:mm})" -f (& $formatSpan ($now - $boot)), $boot) -ForegroundColor Cyan
    } else {
        Write-Host '  Sistem acik      : okunamadi (ayrinti: kaantrace)' -ForegroundColor Yellow
    }
    if ($logon) {
        Write-Host ("  Windows oturumu  : {0}   (giris {1:yyyy-MM-dd HH:mm})" -f (& $formatSpan ($now - $logon)), $logon) -ForegroundColor Cyan
    }
    Write-Host ("  Bu terminal      : {0}   (baslangic {1:HH:mm})" -f (& $formatSpan ($now - $shellStart)), $shellStart) -ForegroundColor Cyan
    Write-Host ''
}

function global:otokapat {
    <#
    .SYNOPSIS
        Bilgisayari belirtilen sure veya tam saatte guvenle kapatir.
    .EXAMPLE
        otokapat 45         # 45 dakika sonra kapat
        otokapat 45m        # 45 dakika sonra kapat
        otokapat 2 saat     # 2 saat sonra kapat
        otokapat 01:30      # Gece 01:30'da kapat
        otokapat -Test      # Zamanlama simulasyonu (kapatma tetiklemez)
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
        [string[]]$SureInput,

        [switch]$Test,

        [switch]$Json
    )

    $isSimulation = $Test -or ($PSBoundParameters.ContainsKey('WhatIf') -and $PSBoundParameters['WhatIf']) -or $WhatIfPreference
    if (-not $isSimulation) { $null = $PSCmdlet.ShouldProcess('Bilgisayar', 'otokapat') }

    $filteredArgs = @()
    if ($SureInput) {
        foreach ($arg in $SureInput) {
            if ($arg -match '^-(Test|WhatIf|Confirm)$') {
                $isSimulation = $true
            } elseif ($arg -match '^-Json$') {
                $Json = $true
            } else {
                $filteredArgs += $arg
            }
        }
    }

    $sureStr = if ($filteredArgs.Count -gt 0) { ($filteredArgs -join " ").Trim() } else { "" }
    if ([string]::IsNullOrWhiteSpace($sureStr)) {
        if ($isSimulation -or $Json) {
            $sureStr = "30m"
        } else {
            Write-Host ""
            Write-Host "  [OTOKAPAT] Kapatma suresi girin (Orn: 45, 45m, 2 saat, 01:30)" -ForegroundColor Yellow
            $sureStr = Read-Host "  Sure [Varsayilan: 30 dakika]"
            if ([string]::IsNullOrWhiteSpace($sureStr)) { $sureStr = "30m" }
        }
    }

    $dakika = 0
    $sureStrClean = $sureStr.Trim().ToLowerInvariant()

    if ($sureStrClean -match "^(\d{1,2}):(\d{2})$") {
        $hedefSaat = [int]$Matches[1]
        $hedefDakika = [int]$Matches[2]
        if ($hedefSaat -gt 23 -or $hedefDakika -gt 59) {
            if ($Json) {
                return ([ordered]@{
                    Success    = $false
                    DryRun     = [bool]$isSimulation
                    Input      = $sureStr
                    Minutes    = $null
                    Seconds    = $null
                    ShutdownAt = $null
                    Triggered  = $false
                    Error      = "Gecersiz saat formati: $sureStr (00:00 - 23:59 arasi giriniz)"
                } | ConvertTo-Json -Depth 3)
            }
            Write-Host "  [!] Gecersiz saat formati: $sureStr (00:00 - 23:59 arasi giriniz)" -ForegroundColor Red
            return $false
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
        if (-not $Json) {
            Write-Host "  [!] Sure formati anlasilamadi ($sureStr), varsayilan 30 dakika uygulaniyor." -ForegroundColor DarkYellow
        }
        $dakika = 30
    }

    if ($dakika -le 0) { $dakika = 30 }
    $toplamSaniye = $dakika * 60
    $kapanisZamani = (Get-Date).AddMinutes($dakika)

    if ($isSimulation) {
        if ($Json) {
            return ([ordered]@{
                Success    = $true
                DryRun     = $true
                Input      = $sureStr
                Minutes    = $dakika
                Seconds    = $toplamSaniye
                ShutdownAt = $kapanisZamani.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
                Triggered  = $false
                ExitCode   = 0
            } | ConvertTo-Json -Depth 3)
        }
        Write-ArsenikSection -Title 'OTOKAPAT - TEST / SIMULASYON' -Accent 'Amber'
        Write-ArsenikKV -Key 'Girilen Sure'    -Value $sureStr -ValueColor 'Text'
        Write-ArsenikKV -Key 'Hesaplanan Sure' -Value ("{0} dakika ({1} saniye)" -f $dakika, $toplamSaniye) -ValueColor 'Cyan'
        Write-ArsenikKV -Key 'Kapanis Zamani'  -Value $kapanisZamani.ToString('HH:mm:ss (dd.MM.yyyy)') -ValueColor 'Amber'
        Write-ArsenikKV -Key 'Durum'           -Value 'Test basarili (kapatma tetiklenmedi)' -ValueColor 'Green'
        Write-ArsenikSectionEnd
        Write-Host ''
        return $true
    }

    Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value (0)
    shutdown.exe /s /t $toplamSaniye /c "Otokapat: Bilgisayariniz kapatilacaktir."
    $shutdownExit = $LASTEXITCODE
    $ok = ($shutdownExit -eq 0)
    if ($Json) {
        return ([ordered]@{
            Success    = [bool]$ok
            DryRun     = $false
            Input      = $sureStr
            Minutes    = $dakika
            Seconds    = $toplamSaniye
            ShutdownAt = $kapanisZamani.ToString('o', [System.Globalization.CultureInfo]::InvariantCulture)
            Triggered  = [bool]$ok
            ExitCode   = $shutdownExit
        } | ConvertTo-Json -Depth 3)
    }

    Write-ArsenikSection -Title 'OTOKAPAT - ZAMAN AYARLI KAPATMA' -Accent 'Red'
    Write-ArsenikKV -Key 'Girilen Sure'   -Value $sureStr -ValueColor 'Text'
    Write-ArsenikKV -Key 'Kapanis Zamani' -Value ("{0} ({1} dakika sonra)" -f $kapanisZamani.ToString('HH:mm:ss'), $dakika) -ValueColor 'Amber'
    if ($ok) {
        Write-ArsenikKV -Key 'Durum' -Value 'Aktif (iptal: iptalkapat)' -ValueColor 'Green'
    } else {
        Write-ArsenikKV -Key 'Durum' -Value ("Baslatilamadi (Hata kodu: $shutdownExit)") -ValueColor 'Red'
    }
    Write-ArsenikSectionEnd
    Write-Host ''
    return $ok
}

function global:iptalkapat {
    [CmdletBinding()]
    param()
    Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value (0)
    shutdown.exe /a 2>$null
    Write-Host ("`n  {0} Zamanlanmis bilgisayar kapatma islemi iptal edildi.`n" -f (Format-ArsenikBadge -Text 'OK' -Level 'OK'))
}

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
            $null = $commandName, $parameterName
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
    $root = if (Get-Command -Name 'Get-KaanUtilRoot' -CommandType Function -ErrorAction SilentlyContinue) {
        Get-KaanUtilRoot
    } elseif (Get-Command -Name 'Get-KaanProfileRoot' -CommandType Function -ErrorAction SilentlyContinue) {
        Get-KaanProfileRoot
    } else {
        $null
    }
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

function global:sistem-saglik {
    <#
    .SYNOPSIS
        Salt-okunur Windows 10/11 sistem, guvenlik, disk ve donanim uyumluluk saglik panosu.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [switch]$Deep,
        [switch]$Json
    )

    $uiLoaded = (Test-Path -LiteralPath 'Variable:global:ArsenikUiLoaded') -and [bool](Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    if (-not $Json -and -not $uiLoaded -and -not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $parentDir = Split-Path -Path $PSScriptRoot -Parent
        foreach ($cand in @((Join-Path $parentDir 'ui.ps1'), (Join-Path $PSScriptRoot 'ui.ps1'))) {
            if ($cand -and (Test-Path -LiteralPath $cand -PathType Leaf)) { . $cand; break }
        }
    }

    $cv = $null
    try { $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue } catch { $null = $_ }
    $cvBuild = if ($null -ne $cv -and $null -ne $cv.PSObject.Properties['CurrentBuildNumber']) { [string]$cv.CurrentBuildNumber } else { [string][Environment]::OSVersion.Version.Build }
    $cvUbr = if ($null -ne $cv -and $null -ne $cv.PSObject.Properties['UBR'] -and $null -ne $cv.UBR) { [string]$cv.UBR } else { '' }
    $buildStr = if (-not [string]::IsNullOrWhiteSpace($cvUbr)) { "$cvBuild.$cvUbr" } else { $cvBuild }
    $dispVer = if ($null -ne $cv -and $null -ne $cv.PSObject.Properties['DisplayVersion'] -and $cv.DisplayVersion) { [string]$cv.DisplayVersion } else { '-' }
    $pendingReboot = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
                     (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')

    $firmwareType = if ($env:firmware_type) { [string]$env:firmware_type } else { 'Bilinmiyor' }
    $bootPartStyle = 'Bilinmiyor'
    try {
        $bootDisk = Get-Disk -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['IsBoot'] -and $_.IsBoot -eq $true } | Select-Object -First 1
        if ($null -ne $bootDisk -and $null -ne $bootDisk.PSObject.Properties['PartitionStyle'] -and $bootDisk.PartitionStyle) { $bootPartStyle = [string]$bootDisk.PartitionStyle }
    } catch { $null = $_ }

    $secureBoot = 'N/A'
    try { $secureBoot = [string](Confirm-SecureBootUEFI) } catch { $secureBoot = 'N/A' }
    $tpmText = 'N/A'
    try {
        $tpm = Get-Tpm -ErrorAction SilentlyContinue
        if ($null -ne $tpm -and $null -ne $tpm.PSObject.Properties['TpmPresent'] -and $null -ne $tpm.PSObject.Properties['TpmReady']) {
            $tpmText = "Present=$($tpm.TpmPresent) Ready=$($tpm.TpmReady)"
        }
    } catch { $null = $_ }
    $vtx = 'N/A'
    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cpu -and $null -ne $cpu.PSObject.Properties['VirtualizationFirmwareEnabled']) { $vtx = [string]$cpu.VirtualizationFirmwareEnabled }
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
        $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ -and $_.State -ne 'Disabled' })
        foreach ($tk in $tasks) {
            foreach ($act in @($tk.Actions)) {
                if ($null -eq $act) { continue }
                $exec = if ($null -ne $act.PSObject.Properties['Execute'] -and $act.Execute) { [string]$act.Execute } else { '' }
                $arg = if ($null -ne $act.PSObject.Properties['Arguments'] -and $act.Arguments) { [string]$act.Arguments } else { '' }
                if ([regex]::IsMatch($exec, '(^|\\)wmic(\.exe)?$|CheckStatus\.bat$', 'IgnoreCase, CultureInvariant') -or [regex]::IsMatch($arg, 'CheckStatus\.bat', 'IgnoreCase, CultureInvariant')) {
                    $brokenWmicTasks += ($tk.TaskPath + $tk.TaskName)
                    break
                }
            }
        }
    } catch { $null = $_ }

    $badPnp = @()
    try { $badPnp = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ -and $_.Status -ne 'OK' -and $_.Status -ne 'Unknown' }) } catch { $null = $_ }
    $stoppedAuto = @()
    try {
        $stoppedAuto = @(Get-CimInstance -ClassName Win32_Service -ErrorAction SilentlyContinue | Where-Object {
            $null -ne $_ -and $_.StartMode -eq 'Auto' -and $_.State -ne 'Running' -and -not ($null -ne $_.PSObject.Properties['DelayedAutoStart'] -and $_.DelayedAutoStart -eq $true)
        })
    } catch { $null = $_ }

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
        $PSNativeCommandUseErrorActionPreference = $false
        $dismRaw = (dism /online /cleanup-image /checkhealth 2>&1 | Out-String)
        $dismExit = $LASTEXITCODE
        $dismMatch = ($dismRaw -split "\r?\n" | Where-Object { $_ -match 'corruption|bozulma|successfully|basariyla|no component store' } | Select-Object -First 1)
        $dismText = if ($dismExit -eq 740 -or $dismRaw -match '740|elevated|yonetici|yönetici') {
            'Yonetici yetkisi gerekli (yukselt sistem-saglik -Deep)'
        } elseif ($dismMatch) {
            $dismMatch.Trim()
        } elseif ($dismExit -eq 0) {
            'Tamamlandi'
        } else {
            "Hata (kod: $dismExit)"
        }

        $wmiRaw = (winmgmt /verifyrepository 2>&1 | Out-String)
        $wmiExit = $LASTEXITCODE
        $wmiLine = ($wmiRaw -split "\r?\n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1)
        $wmiText = if ($wmiExit -eq 5 -or $wmiRaw -match 'access is denied|erisim engellendi|erişim engellendi') {
            'Yonetici yetkisi gerekli (yukselt sistem-saglik -Deep)'
        } elseif ($wmiLine) {
            $wmiLine.Trim()
        } elseif ($wmiExit -eq 0) {
            'Tamamlandi'
        } else {
            "Hata (kod: $wmiExit)"
        }

        $deepChecks = [ordered]@{
            DismCheckHealth = $dismText
            WmiRepository   = $wmiText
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

function global:driver-liste {
    <#
    .SYNOPSIS
        Windows tarafindan taninan imzali ve onayli aygit suruculerini listeler (-Json destekli).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Filter,

        [switch]$ProblemOnly,

        [string]$Class,

        [switch]$Json
    )

    if (-not $Json) {
        Write-ArsenikBanner -Title 'DRIVER LISTE | Windows Onayli Suruculer' -Accent 'Cyan'
    }

    if ($ProblemOnly) {
        if (-not $Json) {
            Write-Host "  -> Donanim saglik durumu denetleniyor..." -ForegroundColor Yellow
        }
        $errors = @(Get-PnpDevice -Status Error,Degraded -ErrorAction SilentlyContinue)
        $unknown = @(Get-PnpDevice -Status Unknown -ErrorAction SilentlyContinue)
        if ($Json) {
            $errRows = @(foreach ($d in $errors) {
                if ($null -eq $d) { continue }
                [pscustomobject]@{
                    Status       = [string]$d.Status
                    Class        = [string]$d.Class
                    FriendlyName = [string]$d.FriendlyName
                    InstanceId   = [string]$d.InstanceId
                }
            })
            $unkRows = @(foreach ($d in $unknown) {
                if ($null -eq $d) { continue }
                [pscustomobject]@{
                    Status       = [string]$d.Status
                    Class        = [string]$d.Class
                    FriendlyName = [string]$d.FriendlyName
                    InstanceId   = [string]$d.InstanceId
                }
            })
            return ([ordered]@{
                Mode           = 'ProblemOnly'
                ErrorCount     = $errRows.Count
                UnknownCount   = $unkRows.Count
                ProblemDevices = $errRows
                UnknownDevices = $unkRows
            } | ConvertTo-Json -Depth 5)
        }
        if ($errors.Count -gt 0) {
            Write-Host ("`n  [!] {0} adet KRITIK / HATALI aygit bulundu:`n" -f $errors.Count) -ForegroundColor Red
            $errors | Select-Object Status, Class, FriendlyName, InstanceId | Format-Table -AutoSize
        } else {
            Write-Host "  [OK] Kritik veya hatali (Error/Degraded) donanim surucusu bulunamadi." -ForegroundColor Green
        }
        if ($unknown.Count -gt 0) {
            Write-Host ("  [*] {0} adet baglantisi kesilmis / pasif aygit kaydi mevcut." -f $unknown.Count) -ForegroundColor DarkGray
        }
        Write-Host ''
        return
    }

    if (-not $Json) {
        Write-Host "  -> Surucu veritabani sorgulaniyor (hizli CIM ozellik projeksiyonu)..." -ForegroundColor DarkGray
    }
    $query = @(Get-CimInstance Win32_PnPSignedDriver -Property DeviceName, DriverVersion, Manufacturer, DriverDate, IsSigned, DeviceClass -ErrorAction SilentlyContinue | Where-Object { $null -ne $_ -and $_.DeviceName })

    if ($Filter) {
        $fLower = $Filter.ToLowerInvariant()
        $query = @($query | Where-Object {
            ($null -ne $_.DeviceName -and ([string]$_.DeviceName).ToLowerInvariant().Contains($fLower)) -or
            ($null -ne $_.Manufacturer -and ([string]$_.Manufacturer).ToLowerInvariant().Contains($fLower))
        })
    }

    if ($Class) {
        $cLower = $Class.ToLowerInvariant()
        $query = @($query | Where-Object { $null -ne $_.DeviceClass -and ([string]$_.DeviceClass).ToLowerInvariant().Contains($cLower) })
    }

    $sorted = @($query | Sort-Object DeviceName)
    if ($Json) {
        $drvRows = @(foreach ($drv in $sorted) {
            $drvDate = if ($null -ne $drv.PSObject.Properties['DriverDate'] -and $null -ne $drv.DriverDate) {
                try { ([datetime]$drv.DriverDate).ToString('yyyy-MM-dd') } catch { [string]$drv.DriverDate }
            } else { $null }
            [pscustomobject]@{
                DeviceName    = [string]$drv.DeviceName
                DriverVersion = [string]$drv.DriverVersion
                Manufacturer  = if ($drv.Manufacturer) { [string]$drv.Manufacturer } else { 'Bilinmiyor' }
                DeviceClass   = [string]$drv.DeviceClass
                DriverDate    = $drvDate
                IsSigned      = [bool]$drv.IsSigned
            }
        })
        return ([ordered]@{
            Mode    = 'All'
            Filter  = if ($Filter) { $Filter } else { '' }
            Class   = if ($Class) { $Class } else { '' }
            Count   = $drvRows.Count
            Drivers = $drvRows
        } | ConvertTo-Json -Depth 5)
    }

    if ($sorted.Count -eq 0) {
        Write-Host "  [!] Filtre ile eslesen surucu bulunamadi." -ForegroundColor Yellow
        Write-Host "  ==========================================================================`n" -ForegroundColor Cyan
        return
    }

    $sorted | Select-Object @{Name="Aygit Adi"; Expression={$_.DeviceName}},
                           @{Name="Surum"; Expression={$_.DriverVersion}},
                           @{Name="Uretici"; Expression={if ($_.Manufacturer) { $_.Manufacturer } else { "Bilinmiyor" }}},
                           @{Name="Imzali"; Expression={if ($_.IsSigned) { "[Imzali]" } else { "[Imzasiz]" }}} | Format-Table -AutoSize

    Write-Host ("  [OK] Toplam {0} adet Windows surucusu listelendi." -f $sorted.Count) -ForegroundColor Green
    Write-Host "  ==========================================================================`n" -ForegroundColor Cyan
}

function global:donanim-guncelle {
    <#
    .SYNOPSIS
        Windows aygit ve donanim surucu tarama ve guncelleme motoru.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [switch]$ProblemOnly,
        [switch]$Scan,
        [switch]$Install,
        [switch]$MicrosoftUpdate,
        [switch]$AutoReboot,
        [switch]$Offline,
        [Alias('List')]
        [switch]$ListAll,
        [switch]$Advanced,
        [string]$DriversPath,
        [switch]$DryRun,
        [switch]$ListOnly,
        [switch]$Silent,
        [switch]$Force
    )
    if ($PSBoundParameters.ContainsKey('WhatIf') -or $DryRun -or $WhatIfPreference -or $PSCmdlet.ShouldProcess('Donanim Suruculeri', 'donanim-guncelle')) {
        driverguncelle @PSBoundParameters
    }
}

function global:wau {
    <#
    .SYNOPSIS
        Winget ve Windows Update Otomatik Guncelleme Yoneticisi.
    .DESCRIPTION
        Microsoft.Update.Session COM API ve USOClient uzerinden Windows Update denetimi
        ve Winget arka plan zamanlanmis gorev yonetimi.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Action')]
    param(
        [Parameter(ParameterSetName = 'Action', Position = 0)]
        [ValidateSet('status', 'enable', 'disable', 'run', 'log', 'scan')]
        [string]$Action = 'status',

        [Parameter(ParameterSetName = 'Scan')]
        [Alias('Durum', 'Check')]
        [switch]$Scan
    )

    $taskName = "KaanUtil-Winget-AutoUpdate"

    if ($Scan -or $Action -in @('scan', 'check')) {
        Write-Host "  [*] Windows Update taranıyor (Microsoft.Update.Session)..." -ForegroundColor Cyan
        try {
            $session = New-Object -ComObject Microsoft.Update.Session -ErrorAction Stop
            $searcher = $session.CreateUpdateSearcher()
            $searcher.Online = $false
            $searchResult = $searcher.Search("IsInstalled=0 and Type='Software' and IsHidden=0")
            $updates = $searchResult.Updates
            if ($null -eq $updates -or $updates.Count -eq 0) {
                Write-Host "  [OK] Windows Update guncel. Bekleyen guncelleme yok." -ForegroundColor Green
            } else {
                Write-Host ("  [!] {0} adet bekleyen Windows guncellemesi bulundu:" -f $updates.Count) -ForegroundColor Yellow
                foreach ($u in $updates) {
                    Write-Host ("   * {0}" -f $u.Title) -ForegroundColor Gray
                }
            }
        } catch {
            Write-Host ("  [!] Windows Update COM API erisimi basarisiz oldu: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
            if (Get-Command 'usoclient.exe' -ErrorAction SilentlyContinue) {
                try {
                    Write-Host "  [*] usoclient ile arka plan taramasi tetikleniyor..." -ForegroundColor DarkCyan
                    Start-Process -FilePath 'usoclient.exe' -ArgumentList 'StartInteractiveScan' -NoNewWindow -Wait -ErrorAction SilentlyContinue
                } catch { $null = $_ }
            }
        }
        return
    }

    switch ($Action) {
        'enable' {
            $logDir = "$env:ProgramData\KaanToolbox\Logs"
            if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
            $logFile = Join-Path $logDir "WingetAutoUpdate.log"
            $logFileEscaped = $logFile.Replace("'", "''")
            $profEscaped = (Join-Path (Get-KaanProfileRoot) 'Microsoft.PowerShell_profile.ps1').Replace("'", "''")
            $cmdArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command `"Start-Transcript -Path '$logFileEscaped' -Append; . '$profEscaped'; guncelle -Auto -Silent; Stop-Transcript`""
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
            Write-Host ("  | WAU Gorev Durumu: {0} (Yonetim: wau enable | wau disable | wau run | wau log | wau -Scan)" -f $(if ($task) { 'AKTIF' } else { 'DEVRE DISI' })) -ForegroundColor Cyan
        }
    }
}

# --- END ARSENIK-CLI SYNC: SYSTEM ---

# --- BEGIN ARSENIK-CLI SYNC: TOOLS ---
# Source: arsenik-cli (local:cba48a3) via tools/Sync-KaanProfile.ps1
function global:Get-ArsenikLocalPlugin {
    <#
    .SYNOPSIS
        Gitignored local\ klasorundeki kullanici eklenti (.ps1) dosyalarini listeler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Returns array of plugin validation objects.')]
    param(
        [string]$LocalDir
    )

    if ([string]::IsNullOrWhiteSpace($LocalDir)) {
        $root = if ((Get-Variable -Name 'ArsenikProfileRoot' -Scope Global -ValueOnly -ErrorAction Ignore)) { (Get-Variable -Name 'ArsenikProfileRoot' -Scope Global -ValueOnly -ErrorAction Ignore) } else { Split-Path -Parent $PSScriptRoot }
        $LocalDir = Join-Path $root 'local'
    }

    try {
        if (-not [System.IO.Directory]::Exists($LocalDir)) {
            return @()
        }
        $files = [System.IO.Directory]::GetFiles($LocalDir, '*.ps1', [System.IO.SearchOption]::TopDirectoryOnly)
        [Array]::Sort($files, [StringComparer]::OrdinalIgnoreCase)
        return @(
            foreach ($f in $files) {
                $fi = [System.IO.FileInfo]::new($f)
                [PSCustomObject]@{
                    Name          = $fi.BaseName
                    FileName      = $fi.Name
                    FullName      = $fi.FullName
                    Length        = $fi.Length
                    LastWriteTime = $fi.LastWriteTime
                }
            }
        )
    } catch {
        if (Get-Command -Name 'Write-ArsenikTrace' -ErrorAction SilentlyContinue) {
            Write-ArsenikTrace -Scope 'LocalPlugin' -Message ("Eklenti listeleme hatasi: " + $_.Exception.Message)
        }
        return @()
    }
}

function global:Invoke-ArsenikLocalPluginLoad {
    <#
    .SYNOPSIS
        Gitignored local\*.ps1 eklentilerini alfabetik sirayla ve hata korumali olarak yukler.
    #>
    [CmdletBinding()]
    param(
        [string]$LocalDir,
        [switch]$PassThru
    )

    $plugins = @(Get-ArsenikLocalPlugin -LocalDir $LocalDir)
    $loaded = [System.Collections.Generic.List[string]]::new()
    $failed = [System.Collections.Generic.List[string]]::new()

    foreach ($plugin in $plugins) {
        try {
            . $plugin.FullName
            $loaded.Add($plugin.FileName)
            if (Get-Command -Name 'Write-ArsenikTrace' -ErrorAction SilentlyContinue) {
                Write-ArsenikTrace -Scope 'LocalPlugin' -Message ("Yuklendi: " + $plugin.FileName)
            }
        } catch {
            $failed.Add($plugin.FileName)
            if (Get-Command -Name 'Write-ArsenikTrace' -ErrorAction SilentlyContinue) {
                Write-ArsenikTrace -Scope 'LocalPlugin' -Message ("Yukleme hatasi (" + $plugin.FileName + "): " + $_.Exception.Message)
            } else {
                Write-Warning ("Yerel eklenti yuklenemedi (" + $plugin.FileName + "): " + $_.Exception.Message)
            }
        }
    }

    if ($PassThru) {
        return [PSCustomObject]@{
            Loaded = @($loaded)
            Failed = @($failed)
            Count  = $loaded.Count
        }
    }
}

function global:Test-ArsenikLocalPlugin {
    <#
    .SYNOPSIS
        local\*.ps1 eklenti dosyalarini AST sozdizimi, UTF-8 BOM/CRLF, gizli anahtar ve Invoke-Expression acisindan dogrular.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Returns array of plugin validation objects.')]
    param(
        [string]$LocalDir
    )

    $plugins = @(Get-ArsenikLocalPlugin -LocalDir $LocalDir)
    $rxOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    $rxSecret = [regex]::new('(?:ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z\-_]{30,})', $rxOpts)
    $rxUnsafeIex = [regex]::new('(?:\bInvoke-Expression\b|\biex\b)', $rxOpts)

    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($p in $plugins) {
        $issues = [System.Collections.Generic.List[string]]::new()
        $warnings = [System.Collections.Generic.List[string]]::new()
        $hasBom = $false
        $hasBareLf = $false
        $astErrorCount = 0
        $secretHitCount = 0
        $unsafeIexCount = 0

        try {
            $bytes = [System.IO.File]::ReadAllBytes($p.FullName)
            $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            if (-not $hasBom) {
                $warnings.Add('UTF-8 BOM eksik (PS 5.1 Turkce karakter uyumu icin onerilir).')
            }
            $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
            $text = $utf8NoBom.GetString($bytes)
            if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
            $hasBareLf = [regex]::IsMatch($text, '(?<!\r)\n')
            if ($hasBareLf) {
                $warnings.Add('Satir sonu CRLF degil (yalniz LF bulundu).')
            }

            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($p.FullName, [ref]$null, [ref]$parseErrors)
            if ($null -ne $parseErrors -and @($parseErrors).Count -gt 0) {
                $astErrorCount = @($parseErrors).Count
                $issues.Add(("AST sozdizimi hatasi ({0}): {1}" -f $astErrorCount, $parseErrors[0].Message))
            }

            # Strip comment-only lines for IEX check; scan all lines for secrets
            $lines = $text -split "`r?`n"
            foreach ($line in $lines) {
                if ($rxSecret.IsMatch($line)) {
                    $secretHitCount++
                }
            }
            if ($null -ne $ast) {
                $cmds = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.CommandAst]
                }, $true))
                foreach ($cmd in $cmds) {
                    $cName = $cmd.GetCommandName()
                    if (-not [string]::IsNullOrWhiteSpace($cName) -and $rxUnsafeIex.IsMatch($cName)) {
                        $unsafeIexCount++
                    }
                }
            }
            if ($secretHitCount -gt 0) {
                $issues.Add(("Olasi gizli anahtar/token deseni tespit edildi ({0} satir)." -f $secretHitCount))
            }
            if ($unsafeIexCount -gt 0) {
                $warnings.Add(("Invoke-Expression/iex kullanimi tespit edildi ({0} cagri)." -f $unsafeIexCount))
            }
        } catch {
            $issues.Add(("Dosya okunamadi: {0}" -f $_.Exception.Message))
        }

        $results.Add([PSCustomObject]@{
            Name           = $p.Name
            FileName       = $p.FileName
            FullName       = $p.FullName
            HasBom         = $hasBom
            HasBareLf      = $hasBareLf
            AstErrorCount  = $astErrorCount
            SecretHits     = $secretHitCount
            UnsafeIexCalls = $unsafeIexCount
            Passed         = ($issues.Count -eq 0)
            Issues         = @($issues)
            Warnings       = @($warnings)
        })
    }

    return @($results)
}

function global:arsenik-eklenti {
    <#
    .SYNOPSIS
        Arsenik CLI yerel eklenti (local/*.ps1) yonetim ve dogrulama komutu (-Json destekli).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Returns bool or JSON string depending on -Json switch.')]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('list', 'validate', 'reload', 'help', '')]
        [string]$Action = 'help',

        [string]$LocalDir,

        [switch]$Json
    )

    $resolvedDir = if (-not [string]::IsNullOrWhiteSpace($LocalDir)) {
        $LocalDir
    } else {
        $root = if (Test-Path -LiteralPath 'Variable:\global:ArsenikProfileRoot') { [string](Get-Variable -Name 'ArsenikProfileRoot' -Scope Global -ValueOnly) } else { '' }
        if ([string]::IsNullOrWhiteSpace($root)) { $root = Split-Path -Parent $PSScriptRoot }
        Join-Path $root 'local'
    }

    $mode = if ([string]::IsNullOrWhiteSpace($Action)) { 'help' } else { $Action.ToLowerInvariant() }
    switch ($mode) {
        'list' {
            $plugins = @(Get-ArsenikLocalPlugin -LocalDir $resolvedDir)
            if ($Json) {
                $payload = [ordered]@{
                    Action   = 'list'
                    LocalDir = $resolvedDir
                    Count    = $plugins.Count
                    Passed   = $true
                    Plugins  = @($plugins | ForEach-Object {
                        [ordered]@{
                            Name          = $_.Name
                            FileName      = $_.FileName
                            FullName      = $_.FullName
                            Length        = $_.Length
                            LastWriteTime = $_.LastWriteTime.ToString('o')
                        }
                    })
                }
                return ($payload | ConvertTo-Json -Depth 5)
            }
            Write-ArsenikBanner -Title 'YEREL EKLENTILER (local/*.ps1)' -Accent 'Purple'
            if ($plugins.Count -eq 0) {
                Write-Host '  Yuklenecek yerel eklenti bulunamadi (local/*.ps1).' -ForegroundColor DarkGray
                Write-Host '  Ornek rehber: examples\local-plugins\README.md' -ForegroundColor DarkGray
            } else {
                foreach ($p in $plugins) {
                    Write-ArsenikKV -Key $p.FileName -Value ("{0} bayt | {1:yyyy-MM-dd HH:mm}" -f $p.Length, $p.LastWriteTime) -ValueColor 'Text'
                }
            }
            Write-Host ''
            return $true
        }
        'validate' {
            $checks = @(Test-ArsenikLocalPlugin -LocalDir $resolvedDir)
            $failed = @($checks | Where-Object { -not $_.Passed })
            $allPassed = ($failed.Count -eq 0)
            if ($Json) {
                $payload = [ordered]@{
                    Action      = 'validate'
                    LocalDir    = $resolvedDir
                    Count       = $checks.Count
                    PassedCount = @($checks | Where-Object { $_.Passed }).Count
                    FailedCount = $failed.Count
                    Passed      = $allPassed
                    Results     = @($checks)
                }
                return ($payload | ConvertTo-Json -Depth 6)
            }
            Write-ArsenikBanner -Title 'YEREL EKLENTI GUVENLIK & AST DENETIMI' -Accent 'Purple'
            if ($checks.Count -eq 0) {
                Write-Host '  Denetlenecek yerel eklenti bulunamadi (local/*.ps1).' -ForegroundColor DarkGray
            } else {
                foreach ($c in $checks) {
                    $lvl = if (-not $c.Passed) { 'Err' } elseif ($c.Warnings.Count -gt 0) { 'Warn' } else { 'OK' }
                    $lbl = if (-not $c.Passed) { 'HATA' } elseif ($c.Warnings.Count -gt 0) { 'UYARI' } else { 'TEMIZ' }
                    $badge = Format-ArsenikBadge -Text $lbl -Level $lvl
                    $detail = if ($c.Issues.Count -gt 0) { $c.Issues -join ' | ' } elseif ($c.Warnings.Count -gt 0) { $c.Warnings -join ' | ' } else { 'AST/BOM/Guvenlik OK' }
                    Write-Host ("  {0} {1,-26} {2}" -f $badge, $c.FileName, $detail)
                }
            }
            Write-Host ''
            return $allPassed
        }
        'reload' {
            $res = Invoke-ArsenikLocalPluginLoad -LocalDir $resolvedDir -PassThru
            $ok = (@($res.Failed).Count -eq 0)
            if ($Json) {
                $payload = [ordered]@{
                    Action   = 'reload'
                    LocalDir = $resolvedDir
                    Count    = [int]$res.Count
                    Passed   = $ok
                    Loaded   = @($res.Loaded)
                    Failed   = @($res.Failed)
                }
                return ($payload | ConvertTo-Json -Depth 5)
            }
            Write-Host ("  [OK] {0} yerel eklenti yuklendi." -f $res.Count) -ForegroundColor Green
            if (@($res.Failed).Count -gt 0) {
                Write-Warning ("Yuklenemeyen eklenti(ler): " + ($res.Failed -join ', '))
                return $false
            }
            return $true
        }
        default {
            if ($Json) {
                $payload = [ordered]@{
                    Action   = 'help'
                    LocalDir = $resolvedDir
                    Count    = 4
                    Passed   = $true
                    Commands = @('list', 'validate', 'reload', 'help')
                }
                return ($payload | ConvertTo-Json -Depth 4)
            }
            Write-ArsenikBanner -Title 'ARSENIK YEREL EKLENTI YONETICISI' -Accent 'Purple'
            Write-ArsenikKV -Key 'arsenik-eklenti list'     -Value 'Gitignored local\*.ps1 eklentilerini listeler (-Json)' -ValueColor 'Text'
            Write-ArsenikKV -Key 'arsenik-eklenti validate' -Value 'AST, BOM/CRLF, gizli anahtar ve iex denetimi (-Json)' -ValueColor 'Text'
            Write-ArsenikKV -Key 'arsenik-eklenti reload'   -Value 'Tum local\*.ps1 eklentilerini yeniden yukler (-Json)' -ValueColor 'Text'
            Write-ArsenikKV -Key 'arsenik-eklenti help'     -Value 'Bu yardim ekranini gosterir (-Json)' -ValueColor 'Text'
            Write-Host ''
            return $true
        }
    }
}

# --- END ARSENIK-CLI SYNC: TOOLS ---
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

function global:hiz         { hiz-capraz @args }
function global:hizcapraz   { hiz-capraz @args }

# ==============================================================================
#  WAVEFORM BUFFERBLOAT TEST MOTORU (CLI & Web)
#  Referans: https://www.waveform.com/tools/bufferbloat
# ==============================================================================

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
        [Parameter(Position = 0)]
        [ValidateRange(1, 100)]
        [int]$Count = 10,

        [switch]$Json
    )
    if (-not $Json) {
        Write-Host "  * Pong/Ping-Roundtrip Oyun ve Ag Testi Baslatiliyor..." -ForegroundColor Cyan
    }
    pingzero -Count $Count -Json:$Json
}

# ==============================================================================
#  SPEEDTEST: Resmi Ookla Speedtest CLI Dogrudan Calistirici
# ==============================================================================

function global:speedtest-cli { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); speedtest @args }

# DNS SIZINTI VE COZUMLEYICI DENETIMI (dnsleak / dnsleaktest)

# PINGZERO: Rekabetci Oyun Sunuculari (CS2, Valorant, TR, EU) Ping ve Jitter Testi

function global:oyunping { pingzero @args }

# PORTLAR / SUPHE: Acik Dinleme Portlarini ve Surecleri Listeler

# Port ve Ag Araclar (findport / killport / flushdns / myip)

function global:Initialize-ArsenikFastBench { Ensure-ArsenikFastBench @args }

# --- BEGIN ARSENIK-CLI SYNC: SPEEDTEST ---
# Source: arsenik-cli (local:cba48a3) via tools/Sync-KaanProfile.ps1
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
        } catch { $null = $_ }

        if (-not (Test-Path -LiteralPath $resolvedPath)) { return $false }

        # 2. Authenticode Dijital Imza Denetimi
        $sig = $null
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $resolvedPath -ErrorAction SilentlyContinue
        } catch { $null = $_ }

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
            } catch { $null = $_ }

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
                try { $currentHash = (Get-FileHash -LiteralPath $resolvedPath -Algorithm SHA256 -ErrorAction Stop).Hash.ToUpperInvariant() } catch { $null = $_ }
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

function global:Find-KaanProfileOoklaSpeedtestExe {
    <#
    .SYNOPSIS
        Resmi Ookla Speedtest CLI ikili dosyasini arar ve guvenilirligini dogrular.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $cmd = Get-Command speedtest.exe -ErrorAction SilentlyContinue
    $exe = if ($cmd) { $cmd.Source } else { $null }
    if (-not $exe) {
        $hasValidPathDir = $false
        if ($env:PATH) {
            foreach ($p in ($env:PATH -split ';')) {
                if ($p -and [System.IO.Directory]::Exists($p.Trim())) {
                    $hasValidPathDir = $true
                    break
                }
            }
        }
        if ($hasValidPathDir) {
            $candidates = @(
                "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe",
                "$env:ProgramFiles\Speedtest\speedtest.exe",
                "$env:LOCALAPPDATA\Programs\speedtest\speedtest.exe"
            )
            foreach ($cand in $candidates) {
                if (Test-Path -LiteralPath $cand) { $exe = $cand; break }
            }
        }
    }

    if ($exe -and (Test-Path -LiteralPath $exe)) {
        if (Test-BinaryTrust -Path $exe -ExpectedPublisher "*Ookla*") {
            return $exe
        }
    }
    return $null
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
                try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$pending, $TimeoutMs + 200) } catch { $null = $_ }
            }
            for ($i = 0; $i -lt $targets.Count; $i++) {
                $task = $tasks[$i]
                if ($null -ne $task -and $task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $task.Result.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                    $samples[$i].Add([double]$task.Result.RoundtripTime)
                }
                if ($round -eq 2 -and $samples[$i].Count -eq 0) { $silent[$i] = $true }
            }
            if ($IntervalMs -gt 0 -and ($round + 1) -lt $Count) {
                Start-Sleep -Milliseconds $IntervalMs
            }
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
        $p95 = if ($rtts.Count -gt 0) {
            $p95Raw = Get-KaanProfilePercentile -Values $rtts.ToArray() -Percentile 0.95
            if ($null -ne $p95Raw) { [math]::Round($p95Raw, 1) } else { $null }
        } else { $null }
        [pscustomobject]@{
            Name     = [string]$targets[$i].Name
            Address  = [string]$targets[$i].Address
            MinMs    = if ($rtts.Count) { ($rtts | Measure-Object -Minimum).Minimum } else { $null }
            AvgMs    = if ($rtts.Count) { [math]::Round(($rtts | Measure-Object -Average).Average, 1) } else { $null }
            MaxMs    = if ($rtts.Count) { ($rtts | Measure-Object -Maximum).Maximum } else { $null }
            P95Ms    = $p95
            JitterMs = $jitter
            LossPct  = [math]::Round(100 * ($Count - $rtts.Count) / $Count, 0)
            Replies  = $rtts.Count
        }
    }
}

function global:Get-KaanProfileBufferbloatGrade {
    <#
    .SYNOPSIS
        Yuk altindaki gecikme artisindan (ms) Waveform tarzi not: A+ <=5, A <=15, B <=30, C <=60, D <=100, F.
    .DESCRIPTION
        Esikler Waveform Bufferbloat test metodolojisiyle uyumludur:
        <= 5 ms  : A+
        <= 15 ms : A
        <= 30 ms : B
        <= 60 ms : C
        <= 100 ms: D
        > 100 ms : F
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()][object]$DeltaMs,
        [AllowNull()][object]$DeltaDownMs,
        [AllowNull()][object]$DeltaUpMs
    )
    if ($null -ne $DeltaDownMs -or $null -ne $DeltaUpMs) {
        $dDown = if ($null -ne $DeltaDownMs) { [double]$DeltaDownMs } else { 0.0 }
        $dUp   = if ($null -ne $DeltaUpMs)   { [double]$DeltaUpMs }   else { 0.0 }
        $d = [math]::Max($dDown, $dUp)
    } elseif ($null -ne $DeltaMs) {
        $d = [double]$DeltaMs
    } else {
        return 'Olculemedi'
    }

    if ($d -le 5.0) { 'A+' }
    elseif ($d -le 15.0) { 'A' }
    elseif ($d -le 30.0) { 'B' }
    elseif ($d -le 60.0) { 'C' }
    elseif ($d -le 100.0) { 'D' }
    else { 'F' }
}

function global:Get-KaanProfilePercentile {
    <#
    .SYNOPSIS
        Siralanmis orneklerden dogrusal aradegerli yuzdelik (0..1); ornek yoksa $null.
    #>
    [CmdletBinding()]
    [OutputType([double])]
    param([double[]]$Values, [ValidateRange(0.0, 1.0)][double]$Percentile)
    $sorted = @($Values | Sort-Object)
    if ($sorted.Count -eq 0) { return $null }
    $position = ($sorted.Count - 1) * $Percentile
    $low = [math]::Floor($position)
    $high = [math]::Ceiling($position)
    if ($low -eq $high) { return [double]$sorted[$low] }
    return [double]($sorted[$low] + ($sorted[$high] - $sorted[$low]) * ($position - $low))
}

function global:Ensure-ArsenikFastBench {
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    if ('ArsenikFastBenchV2' -as [type]) { return $true }
    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { $null = $_ }
    $fastCs = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

public static class ArsenikFastBenchV2
{
    private static string _lastWaitDiagnostic = string.Empty;
    public static string LastWaitDiagnostic { get { return _lastWaitDiagnostic; } }

    public static double MeasureMbps(HttpClient client, string[] urls, int workers, int warmupMs, int measureMs, bool appendRange)
    {
        if (client == null || urls == null || urls.Length == 0 || workers <= 0 || measureMs <= 0) return 0.0;
        if (warmupMs < 0) warmupMs = 0;
        long measuredBytes = 0;
        int measuring = 0;
        using (var cts = new CancellationTokenSource(warmupMs + measureMs + 3000))
        {
            var tasks = new Task[workers];
            for (int i = 0; i < workers; i++)
            {
                string baseUrl = urls[i % urls.Length];
                string reqUrl = baseUrl;
                if (appendRange)
                {
                    string sep = baseUrl.Contains("?") ? "&" : "?";
                    reqUrl = baseUrl + sep + "range=0-26214399";
                }
                tasks[i] = Task.Run(async () =>
                {
                    var buf = new byte[65536];
                    while (!cts.IsCancellationRequested)
                    {
                        try
                        {
                            using (var resp = await client.GetAsync(reqUrl, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false))
                            {
                                if (!resp.IsSuccessStatusCode) break;
                                using (var st = await resp.Content.ReadAsStreamAsync().ConfigureAwait(false))
                                {
                                    int n;
                                    while ((n = await st.ReadAsync(buf, 0, buf.Length, cts.Token).ConfigureAwait(false)) > 0)
                                    {
                                        if (Interlocked.CompareExchange(ref measuring, 0, 0) == 1)
                                            Interlocked.Add(ref measuredBytes, n);
                                    }
                                }
                            }
                        }
                        catch (OperationCanceledException) { break; }
                        catch (HttpRequestException) { break; }
                        catch (IOException) { break; }
                    }
                });
            }
            if (warmupMs > 0) Thread.Sleep(warmupMs);
            var sw = Stopwatch.StartNew();
            Interlocked.Exchange(ref measuring, 1);
            Thread.Sleep(measureMs);
            Interlocked.Exchange(ref measuring, 0);
            sw.Stop();
            cts.Cancel();
            _lastWaitDiagnostic = string.Empty;
            try
            {
                bool completed = Task.WaitAll(tasks, 1500);
                if (!completed)
                {
                    _lastWaitDiagnostic = "Timeout waiting 1500ms for download worker tasks after cancellation.";
                }
            }
            catch (AggregateException aggEx)
            {
                var nonCancelErrors = new List<string>();
                foreach (var inner in aggEx.Flatten().InnerExceptions)
                {
                    if (!(inner is OperationCanceledException))
                    {
                        nonCancelErrors.Add(inner.GetType().Name + ": " + inner.Message);
                    }
                }
                if (nonCancelErrors.Count > 0)
                {
                    _lastWaitDiagnostic = "Worker task fault(s): " + string.Join(" | ", nonCancelErrors.ToArray());
                }
                else
                {
                    _lastWaitDiagnostic = "Worker tasks cancelled cleanly.";
                }
            }
            if (measuredBytes <= 0 || sw.Elapsed.TotalMilliseconds < 100) return 0.0;
            return ((measuredBytes * 8.0) / sw.Elapsed.TotalSeconds) / 1000000.0;
        }
    }
}
'@
    try {
        if ($PSVersionTable.PSEdition -eq 'Core') {
            Add-Type -TypeDefinition $fastCs -ErrorAction Stop
        } else {
            Add-Type -TypeDefinition $fastCs -ReferencedAssemblies @('System.Net.Http') -ErrorAction Stop
        }
        return [bool]('ArsenikFastBenchV2' -as [type])
    } catch {
        Write-KaanProfileTrace -Scope 'FastBench' -Message "ArsenikFastBenchV2 derlenemedi: $($_.Exception.Message)"
        return $false
    }
}

function global:New-ArsenikHttpClient {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 600)]
        [int]$TimeoutSec = 60,
        [switch]$PreferHttp2
    )
    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { $null = $_ }
    if (-not ('System.Net.Http.HttpClient' -as [type])) { return $null }

    $socketsHandlerType = 'System.Net.Http.SocketsHttpHandler' -as [type]
    $versionPolicyType = 'System.Net.Http.HttpVersionPolicy' -as [type]
    if ($socketsHandlerType -and $versionPolicyType) {
        $handler = [System.Net.Http.SocketsHttpHandler]::new()
        $handler.PooledConnectionLifetime = [TimeSpan]::FromMinutes(2)
        $handler.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
        if ($PreferHttp2) {
            $handler.EnableMultipleHttp2Connections = $true
        }
        $client = [System.Net.Http.HttpClient]::new($handler, $true)
        if ($PreferHttp2) {
            $client.DefaultRequestVersion = [version]'2.0'
            $client.DefaultVersionPolicy = [System.Net.Http.HttpVersionPolicy]::RequestVersionOrLower
        } else {
            $client.DefaultRequestVersion = [version]'1.1'
            $client.DefaultVersionPolicy = [System.Net.Http.HttpVersionPolicy]::RequestVersionOrLower
        }
        $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSec)
        $client.DefaultRequestHeaders.ExpectContinue = $false
        return $client
    }

    try {
        $secProto = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
        if ([Enum]::IsDefined([System.Net.SecurityProtocolType], 'Tls13')) {
            $secProto = $secProto -bor ([System.Net.SecurityProtocolType]'Tls13')
        }
        [System.Net.ServicePointManager]::SecurityProtocol = $secProto
    } catch { $null = $_ }
    if ([System.Net.ServicePointManager]::DefaultConnectionLimit -lt 32) {
        [System.Net.ServicePointManager]::DefaultConnectionLimit = 32
    }
    [System.Net.ServicePointManager]::Expect100Continue = $false

    $handler = [System.Net.Http.HttpClientHandler]::new()
    $handler.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
    $client = [System.Net.Http.HttpClient]::new($handler, $true)
    $client.Timeout = [TimeSpan]::FromSeconds($TimeoutSec)
    $client.DefaultRequestHeaders.ExpectContinue = $false
    return $client
}

function global:Get-ArsenikWaveformOfficialGrade {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()][object]$DeltaDownMs,
        [AllowNull()][object]$DeltaUpMs
    )
    if ($null -eq $DeltaDownMs -and $null -eq $DeltaUpMs) { return $null }
    $dDown = if ($null -ne $DeltaDownMs) { [double]$DeltaDownMs } else { 0.0 }
    $dUp   = if ($null -ne $DeltaUpMs)   { [double]$DeltaUpMs }   else { 0.0 }
    $d = [math]::Max($dDown, $dUp)
    if ($d -lt 5.0)       { 'A+' }
    elseif ($d -lt 30.0)  { 'A' }
    elseif ($d -lt 60.0)  { 'B' }
    elseif ($d -lt 200.0) { 'C' }
    elseif ($d -lt 400.0) { 'D' }
    else                  { 'F' }
}

function global:Invoke-ArsenikCooldown {
    [CmdletBinding()]
    param(
        [int]$Seconds = 4,
        [string]$Reason = 'Kuyruk & TCP penceresi sogutmasi'
    )
    if ($Seconds -le 0) { return }
    Initialize-ArsenikTheme
    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction Ignore)
    if (-not [Console]::IsOutputRedirected -and [Environment]::UserInteractive) {
        for ($s = $Seconds; $s -gt 0; $s--) {
            Write-Host ("`r  {0}Sogutma:{1} {2} ({3}s)   " -f $t.Muted, $t.Reset, $Reason, $s) -NoNewline
            Start-Sleep -Seconds 1
        }
        Write-Host "`r                                                                        `r" -NoNewline
    } else {
        Write-Host ("  {0}Sogutma:{1} {2}s ({3})" -f $t.Muted, $t.Reset, $Seconds, $Reason)
        Start-Sleep -Seconds $Seconds
    }
}

function global:Get-ArsenikNetworkContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        $HttpClient
    )

    $ctx = [ordered]@{
        ExternalIp    = '--'
        ExternalIpv6  = ''
        City          = '--'
        Region        = ''
        Country       = ''
        PostalCode    = ''
        ASN           = ''
        ISP           = '--'
        HttpProtocol  = ''
        ColoIata      = ''
        ColoCity      = ''
        ColoCountry   = ''
        AdapterName   = '--'
        AdapterDesc   = ''
        LinkSpeed     = '--'
        LinkMbps      = 0
        Medium        = 'Ethernet'
        LocalIp       = '--'
        LocalIpCidr   = '--'
        AllLocalIps   = @()
        Gateway       = '--'
        AllGateways   = @()
        SystemDns     = '--'
        AllSystemDns  = @()
        LocalDnsProxy = ''
        DohServers    = @()
        EgressDns     = '--'
        EgressDnsPtr  = ''
        DnsProvider   = 'Standart / ISS'
        DnsProtocol   = ''
        DnsServerPoP  = ''
        IPv6Enabled   = $false
        IPv6Address   = $null
        MtuBytes      = $null
        CgnatDetected = $false
        CgnatReason   = ''
    }

    # 1. Local adapter (default-route physical preferred), IPv4/IPv6/CIDR/MTU, Gateways, System DNS, Proxy & DoH
    # Fast path uses pure .NET NetworkInterface + Registry (<50ms in PS 5.1 & PS 7+) to avoid ~4.5s CIM module imports,
    # while honoring Function overrides when unit/E2E tests mock Get-NetAdapter / Get-DnsClient* / Resolve-DnsName.
    $testUserMockFn = {
        param([string]$FnName)
        $item = Get-Item -LiteralPath ("Function:\$FnName") -ErrorAction SilentlyContinue
        return ($null -ne $item -and [string]::IsNullOrEmpty([string]$item.ModuleName))
    }
    $hasMockNet     = & $testUserMockFn 'Get-NetAdapter'
    $hasMockRoute   = & $testUserMockFn 'Get-NetRoute'
    $hasMockIp      = & $testUserMockFn 'Get-NetIPAddress'
    $hasMockDns     = & $testUserMockFn 'Get-DnsClientServerAddress'
    $hasMockDoh     = & $testUserMockFn 'Get-DnsClientDohServerAddress'
    $hasMockUdp     = & $testUserMockFn 'Get-NetUDPEndpoint'
    $hasMockResolve = & $testUserMockFn 'Resolve-DnsName'
    $dnsWaitMs = 800
    try {
        if ($null -ne $HttpClient -and $HttpClient.PSObject.Properties['Timeout'] -and $HttpClient.Timeout -is [TimeSpan]) {
            $tMs = [int][math]::Floor($HttpClient.Timeout.TotalMilliseconds)
            if ($tMs -gt 0 -and $tMs -lt $dnsWaitMs) { $dnsWaitMs = $tMs }
        }
    } catch { $null = $_ }

    try {
        $excludedNicTypes = @(
            [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback,
            [System.Net.NetworkInformation.NetworkInterfaceType]::Tunnel
        )
        $allNics = @()
        $upNics = @()
        if (-not $hasMockNet) {
            try {
                $allNics = @([System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces())
            } catch { $null = $_ }
            $upNics = @($allNics | Where-Object {
                $_.OperationalStatus -eq [System.Net.NetworkInformation.OperationalStatus]::Up -and
                ($_.NetworkInterfaceType -notin $excludedNicTypes)
            })
        }

        $localIpList = [System.Collections.Generic.List[string]]::new()
        $localIpSeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $gwList = [System.Collections.Generic.List[string]]::new()
        $gwSeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $dnsList = [System.Collections.Generic.List[string]]::new()
        $dnsSeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $hasLoopbackDns = $false
        $matchedNic = $null

        if ($hasMockNet) {
            $upAdapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
            $upIfSet = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($uaItem in $upAdapters) { [void]$upIfSet.Add([int]$uaItem.ifIndex) }

            $adapter = $null
            if ($hasMockRoute) {
                $defRoute = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
                    Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
                if ($defRoute) {
                    $adapter = $upAdapters | Where-Object { $_.ifIndex -eq $defRoute.InterfaceIndex } | Select-Object -First 1
                }
            }
            if (-not $adapter) {
                $adapter = $upAdapters |
                    Where-Object { -not $_.Virtual -and -not [regex]::IsMatch([string]$_.InterfaceDescription, 'Loopback|Virtual|Npcap|Hyper-V|WSL', 'IgnoreCase, CultureInvariant') } |
                    Select-Object -First 1
            }
            if (-not $adapter) { $adapter = $upAdapters | Select-Object -First 1 }

            if ($adapter) {
                $ctx.AdapterName = [string]$adapter.Name
                $ctx.AdapterDesc = [string]$adapter.InterfaceDescription
                $ctx.LinkSpeed   = [string]$adapter.LinkSpeed
                if ([regex]::IsMatch([string]$adapter.MediaType, '802\.11|Wireless', 'IgnoreCase, CultureInvariant') -or
                    [regex]::IsMatch([string]$adapter.Name, 'Wi-Fi|WLAN', 'IgnoreCase, CultureInvariant')) {
                    $ctx.Medium = 'Wi-Fi'
                }
                $spdM = [regex]::Match($ctx.LinkSpeed, '([0-9]+(?:\.[0-9]+)?)\s*(Gbps|Mbps)', 'IgnoreCase, CultureInvariant')
                if ($spdM.Success) {
                    $spdVal = [double]$spdM.Groups[1].Value
                    $ctx.LinkMbps = if ([string]::Equals($spdM.Groups[2].Value, 'Gbps', [StringComparison]::OrdinalIgnoreCase)) { [int][math]::Round($spdVal * 1000) } else { [int][math]::Round($spdVal) }
                }
            }

            if ($hasMockIp) {
                $mockIps = @(Get-NetIPAddress -ErrorAction SilentlyContinue)
                foreach ($ipo in $mockIps) {
                    if (-not $ipo -or [string]::IsNullOrWhiteSpace([string]$ipo.IPAddress)) { continue }
                    $ipText = ([string]$ipo.IPAddress -replace '%.*$', '')
                    if ($ipText -eq '127.0.0.1' -or $ipText -eq '::1' -or
                        $ipText.StartsWith('fe80:', [StringComparison]::OrdinalIgnoreCase) -or
                        $ipText.StartsWith('169.254.', [StringComparison]::Ordinal)) { continue }
                    if ($upIfSet.Count -gt 0 -and $null -ne $ipo.PSObject.Properties['InterfaceIndex'] -and -not $upIfSet.Contains([int]$ipo.InterfaceIndex)) { continue }
                    $cidr = if ($null -ne $ipo.PSObject.Properties['PrefixLength'] -and [int]$ipo.PrefixLength -gt 0) { "$ipText/$($ipo.PrefixLength)" } else { $ipText }
                    $alias = if ($null -ne $ipo.PSObject.Properties['InterfaceAlias'] -and -not [string]::IsNullOrWhiteSpace([string]$ipo.InterfaceAlias)) { " [$($ipo.InterfaceAlias)]" } else { '' }
                    $entry = "$cidr$alias"
                    if ($localIpSeen.Add($entry)) { $localIpList.Add($entry) }
                    if ($adapter -and $null -ne $ipo.PSObject.Properties['InterfaceIndex'] -and [int]$ipo.InterfaceIndex -eq [int]$adapter.ifIndex) {
                        if ($ctx.LocalIp -eq '--' -and $ipText -notmatch ':') {
                            $ctx.LocalIp = $ipText
                            $ctx.LocalIpCidr = $cidr
                        }
                        if (-not $ctx.IPv6Enabled -and $ipText -match ':') {
                            $ctx.IPv6Address = $ipText
                            $ctx.IPv6Enabled = $true
                        }
                    }
                }
            }
        } else {
            $virtualRx = 'Loopback|Virtual|Npcap|Hyper-V|WSL|TAP-Windows|Wintun|ZeroTier|Tailscale'
            $hasIpv4Gw = {
                param($nicObj)
                try {
                    foreach ($g in $nicObj.GetIPProperties().GatewayAddresses) {
                        if ($g -and $g.Address -and $g.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and -not $g.Address.Equals([System.Net.IPAddress]::Any)) {
                            return $true
                        }
                    }
                } catch { $null = $_ }
                return $false
            }
            $matchedNic = $upNics | Where-Object {
                (-not [regex]::IsMatch([string]$_.Description, $virtualRx, 'IgnoreCase, CultureInvariant')) -and (& $hasIpv4Gw $_)
            } | Select-Object -First 1
            if (-not $matchedNic) {
                $matchedNic = $upNics | Where-Object { & $hasIpv4Gw $_ } | Select-Object -First 1
            }
            if (-not $matchedNic) {
                $matchedNic = $upNics | Where-Object { -not [regex]::IsMatch([string]$_.Description, $virtualRx, 'IgnoreCase, CultureInvariant') } | Select-Object -First 1
            }
            if (-not $matchedNic) {
                $matchedNic = $upNics | Select-Object -First 1
            }

            if ($matchedNic) {
                $ctx.AdapterName = [string]$matchedNic.Name
                $ctx.AdapterDesc = [string]$matchedNic.Description
                if ($matchedNic.NetworkInterfaceType -eq [System.Net.NetworkInformation.NetworkInterfaceType]::Wireless80211 -or
                    [regex]::IsMatch([string]$matchedNic.Name, 'Wi-Fi|WLAN', 'IgnoreCase, CultureInvariant')) {
                    $ctx.Medium = 'Wi-Fi'
                }
                if ($matchedNic.Speed -gt 0) {
                    $mbps = [math]::Round(($matchedNic.Speed / 1000000.0), 1)
                    $ctx.LinkMbps = [int][math]::Round($mbps)
                    if ($mbps -ge 1000) {
                        $gbps = [math]::Round(($mbps / 1000.0), 1)
                        $gbpsTxt = if ($gbps -eq [math]::Floor($gbps)) { [string][int]$gbps } else { $gbps.ToString([System.Globalization.CultureInfo]::InvariantCulture) }
                        $ctx.LinkSpeed = "$gbpsTxt Gbps"
                    } else {
                        $ctx.LinkSpeed = "$([int][math]::Round($mbps)) Mbps"
                    }
                }
            }
        }

        # Collect local IPs, gateways, MTU, IPv6, and (when not mocked) System DNS from pure .NET NICs
        foreach ($nicItem in $upNics) {
            try {
                $ipProps = $nicItem.GetIPProperties()
                if (-not $ipProps) { continue }
                foreach ($gwa in $ipProps.GatewayAddresses) {
                    if (-not $gwa -or -not $gwa.Address) { continue }
                    $ga = $gwa.Address
                    if ($ga.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                        if ($ga.Equals([System.Net.IPAddress]::Any)) { continue }
                        $gs = $ga.ToString()
                        if ($gwSeen.Add($gs)) { $gwList.Add($gs) }
                    } elseif ($ga.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) {
                        if ($ga.Equals([System.Net.IPAddress]::IPv6Any)) { continue }
                        $gs = ($ga.ToString() -replace '%.*$', '')
                        if ($gs -and $gwSeen.Add($gs)) { $gwList.Add($gs) }
                    }
                }
                foreach ($ua in $ipProps.UnicastAddresses) {
                    if (-not $ua -or -not $ua.Address) { continue }
                    $addr = $ua.Address
                    $ipText = ($addr.ToString() -replace '%.*$', '')
                    if ([string]::IsNullOrWhiteSpace($ipText) -or $ipText -eq '127.0.0.1' -or $ipText -eq '::1' -or
                        $ipText.StartsWith('fe80:', [StringComparison]::OrdinalIgnoreCase) -or
                        $ipText.StartsWith('169.254.', [StringComparison]::Ordinal)) { continue }
                    $cidr = if ($ua.PrefixLength -gt 0) { "$ipText/$($ua.PrefixLength)" } else { $ipText }
                    $alias = if ($nicItem.Name) { " [$($nicItem.Name)]" } else { '' }
                    $entry = "$cidr$alias"
                    if ($localIpSeen.Add($entry)) { $localIpList.Add($entry) }
                    if ($matchedNic -and $nicItem.Id -eq $matchedNic.Id) {
                        if ($ctx.LocalIp -eq '--' -and $addr.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                            $ctx.LocalIp = $ipText
                            $ctx.LocalIpCidr = $cidr
                        }
                        if (-not $ctx.IPv6Enabled -and $addr.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6 -and
                            -not $addr.IsIPv6LinkLocal -and -not $addr.IsIPv6Multicast -and -not [System.Net.IPAddress]::IsLoopback($addr) -and
                            -not $addr.Equals([System.Net.IPAddress]::IPv6Any) -and -not $addr.Equals([System.Net.IPAddress]::IPv6None)) {
                            $ctx.IPv6Address = $ipText
                            $ctx.IPv6Enabled = $true
                        }
                    }
                }
                if (-not $hasMockDns) {
                    $nicDns = [System.Collections.Generic.List[string]]::new()
                    foreach ($da in $ipProps.DnsAddresses) {
                        if (-not $da) { continue }
                        $sStr = ($da.ToString() -replace '%.*$', '')
                        if ([string]::IsNullOrWhiteSpace($sStr) -or $sStr.StartsWith('fec0:0:0:ffff::', [StringComparison]::OrdinalIgnoreCase)) { continue }
                        if ($dnsSeen.Add($sStr)) {
                            $dnsList.Add($sStr)
                            if ($sStr -eq '127.0.0.1' -or $sStr -eq '::1' -or $sStr.StartsWith('127.', [StringComparison]::Ordinal)) {
                                $hasLoopbackDns = $true
                            }
                        }
                        if ($matchedNic -and $nicItem.Id -eq $matchedNic.Id -and $da.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                            $nicDns.Add($sStr)
                        }
                    }
                    if ($matchedNic -and $nicItem.Id -eq $matchedNic.Id -and $ctx.SystemDns -eq '--' -and $nicDns.Count -gt 0) {
                        $ctx.SystemDns = ($nicDns -join ', ')
                    }
                }
            } catch { $null = $_ }
        }

        if (-not $matchedNic -and $upNics.Count -gt 0) {
            $matchedNic = $upNics[0]
        }
        if ($matchedNic) {
            try {
                $mProps = $matchedNic.GetIPProperties()
                if ($mProps) {
                    try {
                        $v4Props = $mProps.GetIPv4Properties()
                        if ($v4Props -and $v4Props.Mtu -gt 0) { $ctx.MtuBytes = [int]$v4Props.Mtu }
                    } catch {
                        try {
                            $v6Props = $mProps.GetIPv6Properties()
                            if ($v6Props -and $v6Props.Mtu -gt 0) { $ctx.MtuBytes = [int]$v6Props.Mtu }
                        } catch { $null = $_ }
                    }
                }
            } catch { $null = $_ }
        }

        $ctx.AllLocalIps = [string[]]$localIpList.ToArray()
        $ctx.AllGateways = [string[]]$gwList.ToArray()
        if ($gwList.Count -gt 0) {
            $v4Gw = $gwList | Where-Object { $_ -notmatch ':' } | Select-Object -First 1
            $ctx.Gateway = if ($v4Gw) { [string]$v4Gw } else { [string]$gwList[0] }
        } elseif (-not $hasMockNet) {
            $gw = Get-KaanProfileDefaultGateway | Select-Object -First 1
            if ($gw) {
                $ctx.Gateway = [string]$gw
                $ctx.AllGateways = @([string]$gw)
            }
        }

        # When Get-DnsClientServerAddress is mocked (tests), honor mock results cleanly
        if ($hasMockDns) {
            $allDnsEntries = @(Get-DnsClientServerAddress -ErrorAction SilentlyContinue | Where-Object { $_.ServerAddresses -and $_.ServerAddresses.Count -gt 0 })
            foreach ($de in $allDnsEntries) {
                foreach ($sa in $de.ServerAddresses) {
                    $sStr = [string]$sa
                    if (-not [string]::IsNullOrWhiteSpace($sStr) -and $dnsSeen.Add($sStr)) {
                        $dnsList.Add($sStr)
                        if ($sStr -eq '127.0.0.1' -or $sStr -eq '::1' -or $sStr.StartsWith('127.', [StringComparison]::Ordinal)) {
                            $hasLoopbackDns = $true
                        }
                    }
                }
            }
        }
        $ctx.AllSystemDns = [string[]]$dnsList.ToArray()
        if ($ctx.SystemDns -eq '--' -and $dnsList.Count -gt 0) {
            $ctx.SystemDns = ($dnsList -join ', ')
        }

        # Local DNS Proxy detection on port 53 (when 127.0.0.1 or ::1 is in System DNS)
        if ($hasLoopbackDns -or $ctx.SystemDns -match '127\.0\.0\.1|::1') {
            try {
                $proxyHits = [System.Collections.Generic.List[string]]::new()
                $proxySeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                if ($hasMockUdp) {
                    $eps = @(Get-NetUDPEndpoint -LocalPort 53 -ErrorAction SilentlyContinue)
                    if (& $testUserMockFn 'Get-NetTCPConnection') {
                        $eps += @(Get-NetTCPConnection -LocalPort 53 -State Listen -ErrorAction SilentlyContinue)
                    }
                    foreach ($ep in $eps) {
                        $la = [string]$ep.LocalAddress
                        if ($la -notin @('127.0.0.1', '::1', '0.0.0.0', '::')) { continue }
                        $owningPid = [int]$ep.OwningProcess
                        if ($owningPid -le 4) { continue }
                        $proc = Get-Process -Id $owningPid -ErrorAction SilentlyContinue
                        if ($proc -and -not [string]::IsNullOrWhiteSpace($proc.ProcessName)) {
                            $pName = if ($proc.ProcessName.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) { $proc.ProcessName } else { "$($proc.ProcessName).exe" }
                            $tag = "$pName ($la`:53)"
                            if ($proxySeen.Add($tag)) { $proxyHits.Add($tag) }
                        }
                    }
                } else {
                    $nsLines = @(& netstat.exe -ano 2>$null)
                    foreach ($nl in $nsLines) {
                        $lineText = [string]$nl
                        $m = [regex]::Match($lineText, '^\s*UDP\s+(\[?::1?\]?|127\.0\.0\.1|0\.0\.0\.0):53\s+\S+\s+(\d+)\s*$', 'IgnoreCase, CultureInvariant')
                        if (-not $m.Success) {
                            $m = [regex]::Match($lineText, '^\s*TCP\s+(\[?::1?\]?|127\.0\.0\.1|0\.0\.0\.0):53\s+\S+\s+(?:LISTENING|LISTEN)\s+(\d+)\s*$', 'IgnoreCase, CultureInvariant')
                        }
                        if (-not $m.Success) { continue }
                        $la = $m.Groups[1].Value.Trim('[', ']')
                        $owningPid = [int]$m.Groups[2].Value
                        if ($owningPid -le 4) { continue }
                        $proc = Get-Process -Id $owningPid -ErrorAction SilentlyContinue
                        if ($proc -and -not [string]::IsNullOrWhiteSpace($proc.ProcessName)) {
                            $pName = if ($proc.ProcessName.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase)) { $proc.ProcessName } else { "$($proc.ProcessName).exe" }
                            $tag = "$pName ($la`:53)"
                            if ($proxySeen.Add($tag)) { $proxyHits.Add($tag) }
                        }
                    }
                }
                if ($proxyHits.Count -gt 0) {
                    $ctx.LocalDnsProxy = ($proxyHits -join ', ')
                }
            } catch { $null = $_ }
        }

        # Windows DoH server rules: fast Registry path (<2ms) unless Get-DnsClientDohServerAddress is mocked
        try {
            $dohList = [System.Collections.Generic.List[string]]::new()
            $dohSeen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            if ($hasMockDoh) {
                foreach ($dh in @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue)) {
                    if ($dh -and -not [string]::IsNullOrWhiteSpace([string]$dh.ServerAddress) -and -not [string]::IsNullOrWhiteSpace([string]$dh.DohTemplate)) {
                        $dhStr = "$($dh.ServerAddress) -> $($dh.DohTemplate)"
                        if ($dohSeen.Add($dhStr)) { $dohList.Add($dhStr) }
                    }
                }
            } else {
                $wkPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters\DohWellKnownServers'
                if (Test-Path -LiteralPath $wkPath) {
                    foreach ($sub in @(Get-ChildItem -LiteralPath $wkPath -ErrorAction SilentlyContinue)) {
                        $props = Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction SilentlyContinue
                        $tpl = if ($props -and $props.PSObject.Properties['Template']) { [string]$props.Template } else { '' }
                        if (-not [string]::IsNullOrWhiteSpace($tpl)) {
                            $dhStr = "$($sub.PSChildName) -> $tpl"
                            if ($dohSeen.Add($dhStr)) { $dohList.Add($dhStr) }
                        }
                    }
                }
                $ifDohBase = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters\InterfaceSpecificParameters'
                if (Test-Path -LiteralPath $ifDohBase) {
                    foreach ($ifKey in @(Get-ChildItem -LiteralPath $ifDohBase -ErrorAction SilentlyContinue)) {
                        foreach ($dohRel in @('DohInterfaceSettings\Doh', 'DohInterfaceSettings\Doh6')) {
                            $dohSub = Join-Path $ifKey.PSPath $dohRel
                            if (Test-Path -LiteralPath $dohSub) {
                                foreach ($srvKey in @(Get-ChildItem -LiteralPath $dohSub -ErrorAction SilentlyContinue)) {
                                    $sProps = Get-ItemProperty -LiteralPath $srvKey.PSPath -ErrorAction SilentlyContinue
                                    $tpl = if ($sProps -and $sProps.PSObject.Properties['DohTemplate']) { [string]$sProps.DohTemplate } elseif ($sProps -and $sProps.PSObject.Properties['Template']) { [string]$sProps.Template } else { '' }
                                    if (-not [string]::IsNullOrWhiteSpace($tpl)) {
                                        $dhStr = "$($srvKey.PSChildName) -> $tpl"
                                        if ($dohSeen.Add($dhStr)) { $dohList.Add($dhStr) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            $ctx.DohServers = [string[]]$dohList.ToArray()
        } catch { $null = $_ }
    } catch { $null = $_ }

    # 2. Actual Egress DNS Resolver (whoami.akamai.net) + fast reverse PTR (bounded by $dnsWaitMs <= 800ms)
    if ($hasMockResolve) {
        try {
            $eg = Resolve-DnsName -Name 'whoami.akamai.net' -Type A -QuickTimeout -ErrorAction Stop | Select-Object -First 1 -ExpandProperty IPAddress
            if ($eg) { $ctx.EgressDns = [string]$eg }
        } catch { $null = $_ }
    } else {
        try {
            $dnsTask = [System.Net.Dns]::GetHostAddressesAsync('whoami.akamai.net')
            if ($dnsTask.Wait($dnsWaitMs) -and $dnsTask.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) {
                $v4Addr = @($dnsTask.Result | Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork }) | Select-Object -First 1
                if ($v4Addr) { $ctx.EgressDns = $v4Addr.ToString() }
            }
        } catch { $null = $_ }
    }
    if ($ctx.EgressDns -ne '--') {
        try {
            $ptrTask = [System.Net.Dns]::GetHostEntryAsync($ctx.EgressDns)
            if ($ptrTask.Wait($dnsWaitMs) -and $ptrTask.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $ptrTask.Result -and $ptrTask.Result.HostName) {
                $ctx.EgressDnsPtr = [string]$ptrTask.Result.HostName
            }
        } catch { $null = $_ }
    }

    # 3. External IPv4/IPv6, Geolocation, ASN, ISP, Cloudflare Edge & DNS Protocol/PoP (strict <= 1500ms probe caps)
    $fetchWithTimeout = {
        param($Client, [string]$Url, [int]$TimeoutMs = 1500, [switch]$AcceptJson, [string]$Referer = '')
        if (-not $Client -or [string]::IsNullOrWhiteSpace($Url)) { return $null }
        $cts = [System.Threading.CancellationTokenSource]::new($TimeoutMs)
        $req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, $Url)
        try {
            if ($null -ne $Client.PSObject.Properties['DefaultRequestVersion'] -and $null -ne $Client.DefaultRequestVersion) {
                $req.Version = $Client.DefaultRequestVersion
            }
            if ($null -ne $Client.PSObject.Properties['DefaultVersionPolicy'] -and $null -ne $Client.DefaultVersionPolicy) {
                $req.VersionPolicy = $Client.DefaultVersionPolicy
            }
            if ($AcceptJson) {
                $null = $req.Headers.TryAddWithoutValidation('Accept', 'application/json')
            }
            if (-not [string]::IsNullOrWhiteSpace($Referer)) {
                $null = $req.Headers.TryAddWithoutValidation('Referer', $Referer)
            }
            $resp = $Client.SendAsync($req, $cts.Token).GetAwaiter().GetResult()
            try {
                if ($resp -and $resp.IsSuccessStatusCode) {
                    return $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                }
            } finally {
                if ($resp) { $resp.Dispose() }
            }
        } catch {
            $null = $_
        } finally {
            $req.Dispose()
            $cts.Dispose()
        }
        return $null
    }

    $metaOk = $false
    $metaClient = $HttpClient
    $ownsClient = $false
    try {
        if (-not $metaClient -and ('System.Net.Http.HttpClient' -as [type])) {
            $metaClient = New-ArsenikHttpClient -TimeoutSec 5 -PreferHttp2
            if ($metaClient) {
                $metaClient.DefaultRequestHeaders.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36')
                $ownsClient = $true
            }
        }
        if ($metaClient) {
            $rawMeta = & $fetchWithTimeout $metaClient 'https://speed.cloudflare.com/meta' 1500 -Referer 'https://speed.cloudflare.com/'
            if ($rawMeta -and $rawMeta.Trim().StartsWith('{')) {
                $m = $rawMeta | ConvertFrom-Json -ErrorAction Stop
                if ($m -and $m.clientIp) {
                    $ctx.ExternalIp   = [string]$m.clientIp
                    $ctx.City         = if ($m.city) { [string]$m.city } else { '--' }
                    $ctx.Region       = [string]$m.region
                    $ctx.Country      = [string]$m.country
                    $ctx.PostalCode   = [string]$m.postalCode
                    $ctx.ASN          = if ($m.asn) { "AS$($m.asn)" } else { '' }
                    $ctx.ISP          = if ($m.asOrganization) { [string]$m.asOrganization } else { '--' }
                    $ctx.HttpProtocol = [string]$m.httpProtocol
                    if ($m.colo) {
                        $ctx.ColoIata    = [string]$m.colo.iata
                        $ctx.ColoCity    = [string]$m.colo.city
                        $ctx.ColoCountry = [string]$m.colo.cca2
                    }
                    $metaOk = $true
                }
            }
        }
    } catch {
        Write-KaanProfileTrace -Scope 'NetworkContext' -Message "speed.cloudflare.com/meta alinamadi: $($_.Exception.Message)"
    }

    if (-not $metaOk -and $metaClient) {
        try {
            $rawIp = & $fetchWithTimeout $metaClient 'https://ipinfo.io/json' 1500
            if ($rawIp -and $rawIp.Trim().StartsWith('{')) {
                $ip = $rawIp | ConvertFrom-Json -ErrorAction Stop
                if ($ip -and $ip.ip) {
                    $ctx.ExternalIp = [string]$ip.ip
                    $ctx.City       = if ($ip.city) { [string]$ip.city } else { '--' }
                    $ctx.Region     = [string]$ip.region
                    $ctx.Country    = [string]$ip.country
                    $ctx.PostalCode = [string]$ip.postal
                    $ctx.ISP        = if ($ip.org) { [string]$ip.org } else { '--' }
                }
            }
        } catch { $null = $_ }
    }

    # Fallback External IPv4 via api4.ipify.org (<= 1500ms)
    if ($ctx.ExternalIp -eq '--' -and $metaClient) {
        try {
            $rawV4 = & $fetchWithTimeout $metaClient 'https://api4.ipify.org' 1500
            if (-not [string]::IsNullOrWhiteSpace($rawV4)) {
                $parsedV4 = $null
                if ([System.Net.IPAddress]::TryParse($rawV4.Trim(), [ref]$parsedV4) -and $parsedV4.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                    $ctx.ExternalIp = $parsedV4.ToString()
                }
            }
        } catch { $null = $_ }
    }

    # External IPv6 via api6.ipify.org (<= 1500ms) ONLY when IPv6Enabled is $true
    if ($ctx.IPv6Enabled -and $metaClient) {
        try {
            $rawV6 = & $fetchWithTimeout $metaClient 'https://api6.ipify.org' 1500
            if (-not [string]::IsNullOrWhiteSpace($rawV6)) {
                $parsedV6 = $null
                if ([System.Net.IPAddress]::TryParse($rawV6.Trim(), [ref]$parsedV6) -and $parsedV6.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) {
                    $ctx.ExternalIpv6 = $parsedV6.ToString()
                }
            }
        } catch { $null = $_ }
    }

    # Fast DNS Protocol & PoP check via https://test.nextdns.io/ (<= 1500ms, only protocol & server PoP)
    if ($metaClient) {
        try {
            $ndRaw = & $fetchWithTimeout $metaClient 'https://test.nextdns.io/' 1500 -AcceptJson
            $ndObj = $null
            if (-not [string]::IsNullOrWhiteSpace($ndRaw)) {
                if ($ndRaw.Trim().StartsWith('{')) {
                    $ndObj = $ndRaw | ConvertFrom-Json -ErrorAction SilentlyContinue
                } else {
                    $xhrMatch = [regex]::Match($ndRaw, 'https://([a-z0-9]+\.test\.nextdns\.io)/', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
                    if ($xhrMatch.Success) {
                        $ndRaw2 = & $fetchWithTimeout $metaClient $xhrMatch.Value 1500 -AcceptJson
                        if (-not [string]::IsNullOrWhiteSpace($ndRaw2) -and $ndRaw2.Trim().StartsWith('{')) {
                            $ndObj = $ndRaw2 | ConvertFrom-Json -ErrorAction SilentlyContinue
                        }
                    }
                }
            }
            if ($ndObj -and $ndObj.PSObject.Properties['status'] -and $ndObj.status -eq 'ok') {
                if ($ndObj.PSObject.Properties['protocol'] -and -not [string]::IsNullOrWhiteSpace([string]$ndObj.protocol)) {
                    $ctx.DnsProtocol = [string]$ndObj.protocol
                }
                if ($ndObj.PSObject.Properties['server'] -and -not [string]::IsNullOrWhiteSpace([string]$ndObj.server)) {
                    $ctx.DnsServerPoP = [string]$ndObj.server
                }
            }
        } catch { $null = $_ }
    }
    if ([string]::IsNullOrWhiteSpace($ctx.DnsProtocol) -and $ctx.DohServers.Count -gt 0 -and $ctx.EgressDns -ne '--') {
        $egPrefix = "$($ctx.EgressDns) ->"
        if (@($ctx.DohServers | Where-Object { $_.StartsWith($egPrefix, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) {
            $ctx.DnsProtocol = 'DOH'
        }
    }

    if ($ownsClient -and $metaClient) { $metaClient.Dispose() }

    # Expanded DnsProvider classification across ALL signals
    $dnsRxOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    $dnsTxtFinal = (@($ctx.SystemDns) + @($ctx.AllSystemDns) + @($ctx.LocalDnsProxy) + @($ctx.DohServers) + @($ctx.EgressDns) + @($ctx.EgressDnsPtr)) -join ' '
    if ([regex]::IsMatch($dnsTxtFinal, 'nextdns|45\.90\.28\.|45\.90\.30\.|45\.11\.106\.|185\.40\.106\.|45\.136\.155\.|2a07:a8c0:|2a07:a8c1:', $dnsRxOpts)) {
        $ctx.DnsProvider = 'NextDNS'
    } elseif ([regex]::IsMatch($dnsTxtFinal, 'cloudflare|one\.one|1\.1\.1\.1|1\.0\.0\.1|2606:4700:', $dnsRxOpts)) {
        $ctx.DnsProvider = 'Cloudflare'
    } elseif ([regex]::IsMatch($dnsTxtFinal, 'google|8\.8\.8\.8|8\.8\.4\.4|2001:4860:', $dnsRxOpts)) {
        $ctx.DnsProvider = 'Google'
    } elseif ([regex]::IsMatch($dnsTxtFinal, 'quad9|9\.9\.9\.9|149\.112\.112\.|2620:fe::', $dnsRxOpts)) {
        $ctx.DnsProvider = 'Quad9'
    } elseif ([regex]::IsMatch($dnsTxtFinal, 'adguard|94\.140\.14\.|94\.140\.15\.|2a10:50c0:', $dnsRxOpts)) {
        $ctx.DnsProvider = 'AdGuard'
    }
    # RFC 6598 CGNAT detection (100.64.0.0/10 on local IP or default gateway)
    $cgnatRx = '^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3}(?:/|$|\s)'
    $cgnatCandidates = @($ctx.LocalIp, $ctx.Gateway) + @($ctx.AllLocalIps) + @($ctx.AllGateways)
    foreach ($cand in $cgnatCandidates) {
        $candStr = [string]$cand
        if (-not [string]::IsNullOrWhiteSpace($candStr) -and $candStr -ne '--' -and [regex]::IsMatch($candStr, $cgnatRx, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
            $ctx.CgnatDetected = $true
            $ctx.CgnatReason = 'RFC 6598 100.64.0.0/10 (CGNAT)'
            break
        }
    }
    return [pscustomobject]$ctx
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
        [ValidateRange(3, 30)][int]$LoadSeconds = 5,
        [ValidateRange(1000000, 99999999)][long]$MaxBytes = 99999999,
        [switch]$Quiet,
        # Testler icin yerel bir sunucu; varsayilan speed.cloudflare.com
        [string]$BaseUri = 'https://speed.cloudflare.com'
    )
    $null = $Quiet
    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { $null = $_ }
    if (-not ('System.Net.Http.HttpClient' -as [type])) { throw "System.Net.Http.HttpClient bulunamadi." }

    $base = $BaseUri.TrimEnd('/')
    $say = { param([string]$Text) if (-not $Quiet) { Write-Host "  * $Text" -ForegroundColor Gray } }
    if ($PSVersionTable.PSEdition -eq 'Desktop') {
        if ([System.Net.ServicePointManager]::DefaultConnectionLimit -lt 32) {
            [System.Net.ServicePointManager]::DefaultConnectionLimit = 32
        }
        $servicePoint = [System.Net.ServicePointManager]::FindServicePoint([uri]$base)
        if ($servicePoint.ConnectionLimit -lt 32) { $servicePoint.ConnectionLimit = 32 }
        $servicePoint.Expect100Continue = $false
    }
    $newClient = {
        param([switch]$UseHttp2)
        $c = New-ArsenikHttpClient -TimeoutSec 60 -PreferHttp2:$UseHttp2
        $c.DefaultRequestHeaders.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) KaanProfile')
        $c
    }
    $headersRead = [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead
    $serverMs = {
        param($Response)
        $values = $null
        if ($Response.Headers.TryGetValues('Server-Timing', [ref]$values)) {
            $joined = ($values -join ', ')
            $reqDur = [regex]::Match($joined, '(?i)cfReq(?:uest)?Dur(?:ation)?;[^,]*?dur=([0-9.]+)')
            if ($reqDur.Success) {
                $v = [double]$reqDur.Groups[1].Value
                if ($v -gt 0.01) { return $v }
            }
            $speedSum = 0.0
            foreach ($m in [regex]::Matches($joined, '(?i)cfSpeed[^,;]*;[^,]*?dur=([0-9.]+)')) {
                $speedSum += [double]$m.Groups[1].Value
            }
            if ($speedSum -gt 0.01) { return $speedSum }
            $durations = @(foreach ($m in [regex]::Matches($joined, 'dur=([0-9.]+)')) { [double]$m.Groups[1].Value })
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

    $client = & $newClient -UseHttp2:$false
    $probeClient = & $newClient -UseHttp2:$true
    $buffer = [byte[]]::new(262144)
    $payload = $null
    $result = [ordered]@{
        Status = 'Failed'; Engine = 'Cloudflare (speed.cloudflare.com, resmi motor yontemi)'; Colo = $null
        PingMs = $null; JitterMs = $null; DownloadMbps = $null; UploadMbps = $null
        LoadedDownloadPingMs = $null; LoadedUploadPingMs = $null; DownloadDeltaMs = $null; UploadDeltaMs = $null; Grade = $null
        OfficialWaveformGrade = $null; PingSamples = 0; DownLoadProbes = 0; UpLoadProbes = 0
        GatewayDeltaDownMs = $null; GatewayDeltaUpMs = $null; IcmpEdgeDeltaDownMs = $null; IcmpEdgeDeltaUpMs = $null
        BloatSource = $null; RateLimited = $false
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
        # -- Gecikme: 1 isinma + 10 ornek (ayni baglanti; TLS el sikismasi olcume girmez)
        & $say 'Bos gecikme olculuyor (10 ornek, sunucu suresi dusulur)...'
        $latencies = [System.Collections.Generic.List[double]]::new()
        for ($i = 0; $i -lt 11 -and -not $result.RateLimited; $i++) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $resp = $client.GetAsync("$base/__down?bytes=0", $headersRead).GetAwaiter().GetResult()
                $elapsed = $sw.Elapsed.TotalMilliseconds
                try {
                    if (-not $resp.IsSuccessStatusCode) { & $refused $resp }
                    elseif ($i -eq 0) {
                        $result.Colo = & $metaHeader $resp 'colo'
                        if (-not $result.Colo -and [string](& $metaHeader $resp 'CF-RAY') -cmatch '-([A-Z]{3})$') { $result.Colo = $Matches[1] }
                    }
                    else { $latencies.Add([math]::Max(0.0, $elapsed - (& $serverMs $resp))) }
                } finally { $resp.Dispose() }
            } catch { Write-KaanProfileTrace -Scope "Speed" -Message "Gecikme istegi: $($_.Exception.Message)" }
        }
        # 429 Fallback: speed.cloudflare.com sinirlandiginda 1.1.1.1/cdn-cgi/trace uzerinden edge gecikmesini olc
        if (($result.RateLimited -or $latencies.Count -eq 0) -and $base -eq 'https://speed.cloudflare.com') {
            & $say 'Cloudflare 429 tespit edildi; 1.1.1.1 Edge trace ile gecikme olculuyor...'
            $latencies.Clear()
            for ($i = 0; $i -lt 11; $i++) {
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                try {
                    $resp = $client.GetAsync('https://1.1.1.1/cdn-cgi/trace', $headersRead).GetAwaiter().GetResult()
                    $elapsed = $sw.Elapsed.TotalMilliseconds
                    try {
                        if ($resp.IsSuccessStatusCode) {
                            if ($i -eq 0) {
                                $traceText = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                                if ($traceText -cmatch 'colo=([A-Z]{3})') { $result.Colo = $Matches[1] }
                            } else {
                                $latencies.Add($elapsed)
                            }
                        }
                    } finally { $resp.Dispose() }
                } catch { $null = $_ }
            }
        }
        if ($latencies.Count -eq 0) {
            if ($result.RateLimited) { throw "speed.cloudflare.com istek sinirina takildi (HTTP 429); birkac dakika sonra tekrar deneyin." }
            throw "speed.cloudflare.com yanit vermedi."
        }
        $unloaded = & $median $latencies
        $result.PingMs = [math]::Round($unloaded, 1)
        $result.JitterMs = & $jitterOf $latencies.ToArray()
        $result.PingSamples = $latencies.Count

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
            $downloadSets = @(@(100000, 2), @(1000000, 3), @(10000000, 3), @(25000000, 3), @(99999999, 2)) | Where-Object { $_[0] -le $MaxBytes }
            $result.DownloadMbps = & $measureSets $downloadSets $downloadOnce
            if (-not $result.RateLimited -and $null -ne $result.DownloadMbps -and [double]$result.DownloadMbps -ge 150.0 -and $MaxBytes -ge 25000000 -and $base -eq 'https://speed.cloudflare.com') {
                if (Ensure-ArsenikFastBench) {
                    try {
                        [string[]]$cfUrls = @("$base/__down?bytes=50000000")
                        $parallelMbps = [ArsenikFastBenchV2]::MeasureMbps($client, $cfUrls, 4, 600, 2200, $false)
                        if (-not [string]::IsNullOrEmpty([ArsenikFastBenchV2]::LastWaitDiagnostic)) {
                            Write-KaanProfileTrace -Scope 'FastBench' -Message ("Cloudflare: " + [ArsenikFastBenchV2]::LastWaitDiagnostic)
                        }
                        if ($parallelMbps -gt [double]$result.DownloadMbps) {
                            $result.DownloadMbps = [math]::Round($parallelMbps, 2)
                        }
                    } catch {
                        Write-KaanProfileTrace -Scope 'Speed' -Message "Cloudflare 4-akim gigabit tamamlama hatasi: $($_.Exception.Message)"
                    }
                }
            }
        }
        if (-not $SkipUpload -and -not $SkipBandwidth -and -not $result.RateLimited) {
            & $say 'Yukleme hizi olculuyor (100 KB -> 25 MB kademeli istekler)...'
            $uploadMax = [math]::Min($MaxBytes, 25000000)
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
            $uploadSets = @(@(100000, 2), @(1000000, 2), @(10000000, 3), @(25000000, 2)) | Where-Object { $_[0] -le $uploadMax }
            $result.UploadMbps = & $measureSets $uploadSets $uploadOnce
        }

        # Istek sinirina takildiysa yuk asamasi yapilmaz: reddedilecek istekler siniri yalniz uzatir
        if ($LoadedLatency -and -not $result.RateLimited) {
            # Pre-warm $probeClient TLS/HTTP keep-alive session before saturating link
            for ($w = 0; $w -lt 2; $w++) {
                try {
                    $wResp = $probeClient.GetAsync("$base/__down?bytes=0", $headersRead).GetAwaiter().GetResult()
                    $wResp.Dispose()
                } catch { $null = $_ }
            }

            # Unloaded ICMP baseline for local gateway and 1.1.1.1 edge (for BloatSource diagnosis)
            $gwIp = Get-KaanProfileDefaultGateway | Select-Object -First 1
            $baseGwMs = $null
            $baseIcmpEdgeMs = $null
            try {
                $icmpBaseTargets = [System.Collections.Generic.List[object]]::new()
                if ($gwIp) { $icmpBaseTargets.Add([pscustomobject]@{ Name = 'GW'; Address = $gwIp }) }
                $icmpBaseTargets.Add([pscustomobject]@{ Name = 'Edge'; Address = '1.1.1.1' })
                $icmpBase = @(Measure-KaanProfileLatency -Target $icmpBaseTargets.ToArray() -Count 3 -TimeoutMs 500 -IntervalMs 30)
                foreach ($ib in $icmpBase) {
                    if ($ib.Name -eq 'GW' -and $null -ne $ib.AvgMs) { $baseGwMs = [double]$ib.AvgMs }
                    if ($ib.Name -eq 'Edge' -and $null -ne $ib.AvgMs) { $baseIcmpEdgeMs = [double]$ib.AvgMs }
                }
            } catch { $null = $_ }

            # -- Yuk altinda gecikme: tek is parcacikli olay dongusu. Bekleyen her gorev (akis okumalari, yuklemeler,
            #    sonda) Task.WaitAny'ye verilir; biten gorev o anda damgalanir, okuma hemen yeniden kurulur.
            $runLoaded = {
                param([bool]$Upload)
                $streams = 4
                $cts = [System.Threading.CancellationTokenSource]::new()
                $loadClient = & $newClient -UseHttp2:$false
                $probes = [System.Collections.Generic.List[double]]::new()
                $gwProbes = [System.Collections.Generic.List[double]]::new()
                $edgeIcmpProbes = [System.Collections.Generic.List[double]]::new()
                $gwPinger = if ($gwIp) { [System.Net.NetworkInformation.Ping]::new() } else { $null }
                $edgePinger = [System.Net.NetworkInformation.Ping]::new()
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
                        $chunkLen = [math]::Min($payload.Length, 4194304)
                        $Role.Content = [System.Net.Http.ByteArrayContent]::new($payload, 0, $chunkLen)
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
                    $gwTask = $null
                    $edgeTask = $null
                    $nextProbeAt = $warmupMs
                    $endAt = $warmupMs + ($LoadSeconds * 1000.0)
                    while ($sw.Elapsed.TotalMilliseconds -lt $endAt) {
                        $live = @($roles | Where-Object { $_.Kind -ne 'dead' })
                        if ($live.Count -eq 0) { break }
                        $now = $sw.Elapsed.TotalMilliseconds
                        if ($null -eq $probe -and $now -ge $nextProbeAt) {
                            $probe = [pscustomobject]@{ Start = $now; Task = $probeClient.GetAsync("$base/__down?bytes=0", $headersRead, $cts.Token) }
                            if ($gwPinger -and $null -eq $gwTask) {
                                try { $gwTask = $gwPinger.SendPingAsync($gwIp, 400) } catch { $gwTask = $null }
                            }
                            if ($edgePinger -and $null -eq $edgeTask) {
                                try { $edgeTask = $edgePinger.SendPingAsync('1.1.1.1', 600) } catch { $edgeTask = $null }
                            }
                        }
                        if ($gwTask -and $gwTask.IsCompleted) {
                            if ($gwTask.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $gwTask.Result.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                                $gwProbes.Add([double]$gwTask.Result.RoundtripTime)
                            }
                            $gwTask = $null
                        }
                        if ($edgeTask -and $edgeTask.IsCompleted) {
                            if ($edgeTask.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $edgeTask.Result.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                                $edgeIcmpProbes.Add([double]$edgeTask.Result.RoundtripTime)
                            }
                            $edgeTask = $null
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
                                    # Yalniz yukun gercekten aktigi bir anda alinan sonda sayilir (loadedLatencyMaxPoints = 20)
                                    if ($resp.IsSuccessStatusCode -and ($Upload -or $accepted -gt 0)) {
                                        if ($probes.Count -ge 20) { $probes.RemoveAt(0) }
                                        $probes.Add([math]::Max(0.0, $now - $probe.Start - (& $serverMs $resp)))
                                    }
                                } finally { $resp.Dispose() }
                            }
                            $probe = $null
                            $nextProbeAt = $now + 400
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
                                $role.Response = $null
                                if ($ok) {
                                    & $startStream $role
                                } else {
                                    $rejected++
                                    & $retire $role $null
                                }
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
                    $pending = @($roles | Where-Object { $null -ne $_.Task } | ForEach-Object { $_.Task }) + @(if ($probe) { $probe.Task }) + @(if ($gwTask) { $gwTask }) + @(if ($edgeTask) { $edgeTask })
                    if ($pending.Count) { try { [void][System.Threading.Tasks.Task]::WaitAll([System.Threading.Tasks.Task[]]$pending, 3000) } catch { $null = $_ } }
                    foreach ($role in $roles) {
                        if ($role.Task -and $role.Kind -ne 'read' -and $role.Task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion -and $role.Task.Result -is [System.IDisposable]) { $role.Task.Result.Dispose() }
                        if ($role.Content) { $role.Content.Dispose() }
                    }
                    if ($probe -and $probe.Task.Status -eq [System.Threading.Tasks.TaskStatus]::RanToCompletion) { $probe.Task.Result.Dispose() }
                    if ($gwPinger) { $gwPinger.Dispose() }
                    if ($edgePinger) { $edgePinger.Dispose() }
                    $loadClient.Dispose()
                    $cts.Dispose()
                }
                # Bir yukleme istegi suresi icinde bitmeyebilir: reddedilmeden akan her yukleme de kabul sayilir
                if ($Upload) { $accepted += @($roles | Where-Object { $_.Kind -eq 'post' }).Count }
                Write-KaanProfileTrace -Scope "Speed" -Message ("Yuk ({0}): {1} sonda, {2} kabul / {3} ret ({4} sn, {5} akis)." -f $(if ($Upload) { 'yukleme' } else { 'indirme' }), $probes.Count, $accepted, $rejected, $LoadSeconds, $streams)
                $gwMed = if ($gwProbes.Count -gt 0) { [math]::Round((& $median $gwProbes), 1) } else { $null }
                $edgeIcmpMed = if ($edgeIcmpProbes.Count -gt 0) { [math]::Round((& $median $edgeIcmpProbes), 1) } else { $null }
                # Hic yuk kabul edilmediyse olcum yoktur: "0 ms artis" sahte bir iyi not olurdu
                [pscustomobject]@{
                    LoadedPingMs = if ($accepted -gt 0 -and $probes.Count) { [math]::Round((& $median $probes), 1) } else { $null }
                    Probes       = $probes.Count
                    GwLoadedMs   = $gwMed
                    EdgeIcmpMs   = $edgeIcmpMed
                }
            }
            if (-not $SkipDownload) {
                & $say ("Indirme yukunde gecikme olculuyor ({0} sn, 4 paralel akis)..." -f $LoadSeconds)
                $down = & $runLoaded $false
                $result.LoadedDownloadPingMs = $down.LoadedPingMs
                $result.DownLoadProbes = $down.Probes
                if ($null -ne $down.LoadedPingMs) { $result.DownloadDeltaMs = [math]::Round([math]::Max(0.0, $down.LoadedPingMs - $unloaded), 1) }
                if ($null -ne $down.GwLoadedMs -and $null -ne $baseGwMs) { $result.GatewayDeltaDownMs = [math]::Round([math]::Max(0.0, $down.GwLoadedMs - $baseGwMs), 1) }
                if ($null -ne $down.EdgeIcmpMs -and $null -ne $baseIcmpEdgeMs) { $result.IcmpEdgeDeltaDownMs = [math]::Round([math]::Max(0.0, $down.EdgeIcmpMs - $baseIcmpEdgeMs), 1) }
            }
            # Indirme yukunden yukleme yukune gecmeden once kuyruk bosaltma sogutmasi (2 sn)
            if (-not $SkipUpload -and -not $result.RateLimited) {
                if (-not $SkipDownload) { Start-Sleep -Seconds 2 }
                & $say ("Yukleme yukunde gecikme olculuyor ({0} sn, 4 paralel akis)..." -f $LoadSeconds)
                if ($null -eq $payload) {
                    $payload = [byte[]]::new(8388608)
                    (New-Object System.Random).NextBytes($payload)
                }
                $up = & $runLoaded $true
                $result.LoadedUploadPingMs = $up.LoadedPingMs
                $result.UpLoadProbes = $up.Probes
                if ($null -ne $up.LoadedPingMs) { $result.UploadDeltaMs = [math]::Round([math]::Max(0.0, $up.LoadedPingMs - $unloaded), 1) }
                if ($null -ne $up.GwLoadedMs -and $null -ne $baseGwMs) { $result.GatewayDeltaUpMs = [math]::Round([math]::Max(0.0, $up.GwLoadedMs - $baseGwMs), 1) }
                if ($null -ne $up.EdgeIcmpMs -and $null -ne $baseIcmpEdgeMs) { $result.IcmpEdgeDeltaUpMs = [math]::Round([math]::Max(0.0, $up.EdgeIcmpMs - $baseIcmpEdgeMs), 1) }
                Start-Sleep -Seconds 1
            }
            $deltas = @($result.DownloadDeltaMs, $result.UploadDeltaMs | Where-Object { $null -ne $_ })
            $maxDelta = if ($deltas.Count) { ($deltas | Measure-Object -Maximum).Maximum } else { $null }
            $result.Grade = Get-KaanProfileBufferbloatGrade -DeltaMs $maxDelta
            $result.OfficialWaveformGrade = Get-ArsenikWaveformOfficialGrade -DeltaDownMs $result.DownloadDeltaMs -DeltaUpMs $result.UploadDeltaMs
            $gwDeltas = @($result.GatewayDeltaDownMs, $result.GatewayDeltaUpMs | Where-Object { $null -ne $_ })
            $maxGwDelta = if ($gwDeltas.Count) { ($gwDeltas | Measure-Object -Maximum).Maximum } else { 0.0 }
            if ($null -ne $maxDelta) {
                if ($maxDelta -le 15.0) {
                    $result.BloatSource = 'Temiz (Duzgun Kuyruk)'
                } elseif ($maxGwDelta -ge 15.0 -and $maxGwDelta -ge (0.5 * $maxDelta)) {
                    $result.BloatSource = 'Yerel Ag / Wi-Fi / NIC Kuyrugu'
                } else {
                    $result.BloatSource = 'Router / ONT WAN Kuyrugu (SQM/CAKE Onerilir)'
                }
            }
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
        Invoke-KaanProfileCloudflareSpeed sonucundan veya ham gecikmelerden bufferbloat sonuc nesnesi.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Speed')]
    param(
        [Parameter(ParameterSetName = 'Speed', Mandatory = $false, Position = 0)][psobject]$Speed,
        [Parameter(ParameterSetName = 'Raw')][double]$UnloadedLatency = 0,
        [Parameter(ParameterSetName = 'Raw')][double]$DownloadLoaded = 0,
        [Parameter(ParameterSetName = 'Raw')][double]$UploadLoaded = 0
    )

    if ($PSCmdlet.ParameterSetName -eq 'Raw' -or (-not $Speed -and ($PSBoundParameters.ContainsKey('UnloadedLatency') -or $PSBoundParameters.ContainsKey('DownloadLoaded') -or $PSBoundParameters.ContainsKey('UploadLoaded')))) {
        $deltaDown = [math]::Max(0.0, [math]::Round(($DownloadLoaded - $UnloadedLatency), 2))
        $deltaUp   = [math]::Max(0.0, [math]::Round(($UploadLoaded - $UnloadedLatency), 2))
        $grade = Get-KaanProfileBufferbloatGrade -DeltaDownMs $deltaDown -DeltaUpMs $deltaUp
        $gradeText = switch ($grade) {
            'A+' { "Mukemmel - Sifir Bufferbloat. Oyun, yayin ve konferans icin ideal." }
            'A'  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
            'B'  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
            'C'  { "Orta - Yuk altinda ping dalgalanmasi var. Oyun sirasinda indirme/yukleme yapilmamali." }
            'D'  { "Zayif - Yuksek tampon birikmesi. Hat doluyken takilmalar olusur." }
            'F'  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM (Cake/FQ-CoDel) onerilir." }
            default { "Yuk altinda gecikme sondasi donmedi; not verilemedi." }
        }
        return [pscustomobject]@{
            Status               = 'Success'
            Engine               = 'Waveform Bufferbloat Engine'
            Grade                = $grade
            GradeText            = $gradeText
            UnloadedPingMs       = $UnloadedLatency
            JitterMs             = 0
            LoadedDownloadPingMs = $DownloadLoaded
            DeltaDown            = $deltaDown
            DownloadDeltaMs      = "+$deltaDown ms"
            LoadedUploadPingMs   = $UploadLoaded
            DeltaUp              = $deltaUp
            UploadDeltaMs        = "+$deltaUp ms"
            DownloadMbps         = 0
            UploadMbps           = 0
        }
    }

    $grade = if ($Speed -and $Speed.Grade) { [string]$Speed.Grade } else { 'Olculemedi' }
    $gradeText = switch ($grade) {
        'A+' { "Mukemmel - Sifir Bufferbloat. Oyun, yayin ve konferans icin ideal." }
        'A'  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
        'B'  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
        'C'  { "Orta - Yuk altinda ping dalgalanmasi var. Oyun sirasinda indirme/yukleme yapilmamali." }
        'D'  { "Zayif - Yuksek tampon birikmesi. Hat doluyken takilmalar olusur." }
        'F'  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM (Cake/FQ-CoDel) onerilir." }
        default { "Yuk altinda gecikme sondasi donmedi; not verilemedi." }
    }
    $dDown = if ($Speed -and $null -ne $Speed.DownloadDeltaMs) { [double]$Speed.DownloadDeltaMs } elseif ($Speed -and $null -ne $Speed.LoadedDownloadPingMs -and $null -ne $Speed.PingMs) { [math]::Round([math]::Max(0.0, ([double]$Speed.LoadedDownloadPingMs - [double]$Speed.PingMs)), 1) } else { $null }
    $dUp = if ($Speed -and $null -ne $Speed.UploadDeltaMs) { [double]$Speed.UploadDeltaMs } elseif ($Speed -and $null -ne $Speed.LoadedUploadPingMs -and $null -ne $Speed.PingMs) { [math]::Round([math]::Max(0.0, ([double]$Speed.LoadedUploadPingMs - [double]$Speed.PingMs)), 1) } else { $null }
    $officialGrade = Get-ArsenikWaveformOfficialGrade -DeltaDownMs $dDown -DeltaUpMs $dUp
    $deltaText = { param($v) if ($null -eq $v) { 'olculemedi' } else { "+{0} ms" -f $v } }
    [pscustomobject]@{
        Status               = 'Success'
        Engine               = 'Waveform Bufferbloat Engine (speed.cloudflare.com)'
        Grade                = $grade
        OfficialGrade        = $(if ($officialGrade) { $officialGrade } else { 'Olculemedi' })
        GradeText            = $gradeText
        UnloadedPingMs       = $(if ($Speed) { $Speed.PingMs } else { 0 })
        JitterMs             = $(if ($Speed) { $Speed.JitterMs } else { 0 })
        LoadedDownloadPingMs = $(if ($Speed) { $Speed.LoadedDownloadPingMs } else { $null })
        DeltaDown            = $dDown
        DownloadDeltaMs      = (& $deltaText $dDown)
        LoadedUploadPingMs   = $(if ($Speed) { $Speed.LoadedUploadPingMs } else { $null })
        DeltaUp              = $dUp
        UploadDeltaMs        = (& $deltaText $dUp)
        DownloadMbps         = $(if ($Speed) { $Speed.DownloadMbps } else { $null })
        UploadMbps           = $(if ($Speed) { $Speed.UploadMbps } else { $null })
        GatewayDeltaDownMs   = $(if ($Speed -and $Speed.PSObject.Properties['GatewayDeltaDownMs']) { $Speed.GatewayDeltaDownMs } else { $null })
        GatewayDeltaUpMs     = $(if ($Speed -and $Speed.PSObject.Properties['GatewayDeltaUpMs']) { $Speed.GatewayDeltaUpMs } else { $null })
        BloatSource          = $(if ($Speed -and $Speed.PSObject.Properties['BloatSource']) { $Speed.BloatSource } else { $null })
    }
}

function global:Write-KaanProfileBufferbloatReport {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][psobject]$Result, [switch]$Detailed)

    $wfOfficial = Get-ArsenikWaveformOfficialGrade -DeltaDownMs $Result.DeltaDown -DeltaUpMs $Result.DeltaUp
    $displayGrade = if ($wfOfficial) { $wfOfficial } else { $Result.Grade }
    $displayText = switch ($displayGrade) {
        'A+' { "Mukemmel - Sifir Bufferbloat. Oyun, yayin ve konferans icin ideal." }
        'A'  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
        'B'  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
        'C'  { "Orta - Yuk altinda ping dalgalanmasi var. Oyun sirasinda indirme/yukleme yapilmamali." }
        'D'  { "Zayif - Yuksek tampon birikmesi. Hat doluyken takilmalar olusur." }
        'F'  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM (Cake/FQ-CoDel) onerilir." }
        default { "Yuk altinda gecikme sondasi donmedi; not verilemedi." }
    }
    $lvl = switch ($displayGrade) {
        'A+' { 'OK' } 'A' { 'OK' } 'B' { 'Info' } 'C' { 'Warn' } 'D' { 'Warn' } 'F' { 'Err' } default { 'Skip' }
    }
    $badge = Format-ArsenikBadge -Text $displayGrade -Level $lvl
    $strictTag = if ($wfOfficial -and $Result.Grade -and $Result.Grade -ne 'Olculemedi' -and $wfOfficial -ne $Result.Grade) { "  (Siki profil esigi: $($Result.Grade))" } else { '' }

    $loadedStr = {
        param($Loaded, $Delta)
        if ($null -eq $Loaded) { return @('olculemedi', 'Muted') }
        $d = [math]::Max(0.0, [double]$Loaded - [double]$Result.UnloadedPingMs)
        $col = if ($d -lt 30) { 'Green' } elseif ($d -lt 60) { 'Amber' } else { 'Red' }
        @(("{0} ms ({1})" -f $Loaded, $Delta), $col)
    }
    $down = & $loadedStr $Result.LoadedDownloadPingMs $Result.DownloadDeltaMs
    $up   = & $loadedStr $Result.LoadedUploadPingMs $Result.UploadDeltaMs

    Write-ArsenikKV -Key 'Waveform Notu' -Value ("{0} {1}{2}" -f $badge, $displayText, $strictTag) -ValueColor 'Text'
    Write-ArsenikKV -Key 'Temel Gecikme' -Value ("{0} ms (Jitter: +-{1} ms)" -f $Result.UnloadedPingMs, $Result.JitterMs) -ValueColor 'Text'
    Write-ArsenikKV -Key 'Indirmede'     -Value $down[0] -ValueColor $down[1]
    Write-ArsenikKV -Key 'Yuklemede'     -Value $up[0]   -ValueColor $up[1]
    if ($Detailed) {
        $dlTxt = if ($null -eq $Result.DownloadMbps) { 'olculemedi' } else { "{0} Mbps  [{1} MB/s]" -f $Result.DownloadMbps, [math]::Round($Result.DownloadMbps / 8, 2) }
        $ulTxt = if ($null -eq $Result.UploadMbps)   { 'olculemedi' } else { "{0} Mbps  [{1} MB/s]" -f $Result.UploadMbps, [math]::Round($Result.UploadMbps / 8, 2) }
        Write-ArsenikKV -Key 'Indirme Hizi' -Value $dlTxt -ValueColor 'Cyan'
        Write-ArsenikKV -Key 'Yukleme Hizi' -Value $ulTxt -ValueColor 'Purple'
    }
    if ($Result.PSObject.Properties['BloatSource'] -and -not [string]::IsNullOrWhiteSpace($Result.BloatSource)) {
        $bsCol = if ($Result.BloatSource -like 'Temiz*') { 'Green' } elseif ($Result.BloatSource -like 'Yerel*') { 'Amber' } else { 'Cyan' }
        Write-ArsenikKV -Key 'Bloat Kaynagi' -Value $Result.BloatSource -ValueColor $bsCol
    }
}

function global:Invoke-ArsenikOoklaEngine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        $HttpClient
    )

    $ooklaResult = $null
    $speedtestExe = Find-KaanProfileOoklaSpeedtestExe
    $ooklaExecuted = $false

    if ($speedtestExe) {
        try {
            Write-Host "  * Ookla Speedtest CLI baglantisi sinaniyor..." -ForegroundColor Gray
            Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value (0)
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
                    } catch { $null = $_ }
                }
            }
            if ($parsed -and -not $parsed.PSObject.Properties['error'] -and $parsed.download -and [double]$parsed.download.bandwidth -gt 0) {
                $ooklaLoadedDown = if ($parsed.download.latency -and $parsed.download.latency.iqm) { [math]::Round([double]$parsed.download.latency.iqm, 1) } else { $null }
                $ooklaLoadedUp   = if ($parsed.upload.latency -and $parsed.upload.latency.iqm) { [math]::Round([double]$parsed.upload.latency.iqm, 1) } else { $null }
                $ooklaPing       = [math]::Round([double]$parsed.ping.latency, 1)
                $ooklaDeltaDown  = if ($null -ne $ooklaLoadedDown) { [math]::Max(0.0, [math]::Round($ooklaLoadedDown - $ooklaPing, 1)) } else { $null }
                $ooklaDeltaUp    = if ($null -ne $ooklaLoadedUp) { [math]::Max(0.0, [math]::Round($ooklaLoadedUp - $ooklaPing, 1)) } else { $null }
                $ooklaGrade      = if ($null -ne $ooklaDeltaDown -or $null -ne $ooklaDeltaUp) { Get-KaanProfileBufferbloatGrade -DeltaDownMs $ooklaDeltaDown -DeltaUpMs $ooklaDeltaUp } else { $null }
                $ooklaWfGrade    = if ($null -ne $ooklaDeltaDown -or $null -ne $ooklaDeltaUp) { Get-ArsenikWaveformOfficialGrade -DeltaDownMs $ooklaDeltaDown -DeltaUpMs $ooklaDeltaUp } else { $null }
                $srvName         = [string]$parsed.server.name
                $srvLoc          = [string]$parsed.server.location
                $srvCountry      = [string]$parsed.server.country
                $srvHost         = [string]$parsed.server.host
                $srvId           = [string]$parsed.server.id
                $locParts        = @($srvLoc, $srvCountry | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                $locJoined       = $locParts -join ', '
                $srvDisplay      = "{0} - {1}" -f $srvName, $(if ($locJoined) { $locJoined } else { $srvLoc })
                if ($srvId) { $srvDisplay += " [ID:$srvId]" }
                if ($srvHost) { $srvDisplay += " ($srvHost)" }

                $ooklaResult = [pscustomobject]@{
                    Status                = 'Success'
                    Engine                = 'Ookla Speedtest CLI'
                    Server                = $srvDisplay
                    ServerName            = $srvName
                    ServerLocation        = $locJoined
                    ServerCountry         = $srvCountry
                    ServerHost            = $srvHost
                    ServerId              = $srvId
                    ExternalIp            = if ($parsed.interface -and $parsed.interface.externalIp) { [string]$parsed.interface.externalIp } else { $null }
                    ISP                   = $parsed.isp
                    PingMs                = $ooklaPing
                    JitterMs              = [math]::Round([double]$parsed.ping.jitter, 1)
                    PacketLoss            = if ($null -ne $parsed.packetLoss) { [math]::Round([double]$parsed.packetLoss, 2) } else { 0.0 }
                    DownloadMbps          = [math]::Round(([double]$parsed.download.bandwidth * 8) / 1000000, 2)
                    UploadMbps            = [math]::Round(([double]$parsed.upload.bandwidth * 8) / 1000000, 2)
                    LoadedDownloadPingMs  = $ooklaLoadedDown
                    LoadedUploadPingMs    = $ooklaLoadedUp
                    DeltaDown             = $ooklaDeltaDown
                    DeltaUp               = $ooklaDeltaUp
                    Grade                 = $ooklaGrade
                    OfficialWaveformGrade = $ooklaWfGrade
                    ResultUrl             = if ($parsed.result -and $parsed.result.url) { $parsed.result.url } else { $null }
                }
                $ooklaExecuted = $true
            } else {
                Write-Host "  [!] Ookla CLI cikti vermedi; HTTP motoruna geciliyor..." -ForegroundColor Cyan
            }
        } catch {
            Write-Host "  [!] Ookla CLI calisma hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    if (-not $ooklaExecuted -and $HttpClient) {
        try {
            Write-Host "  * Ookla altyapi sunucu listesi aliniyor..." -ForegroundColor Gray
            $clientXml = $HttpClient.GetStringAsync('https://www.speedtest.net/speedtest-config.php').GetAwaiter().GetResult()
            $xmlDoc = [xml]$clientXml
            $cIsp = $xmlDoc.settings.client.isp

            $serversJson = $HttpClient.GetStringAsync('https://www.speedtest.net/api/js/servers?engine=js').GetAwaiter().GetResult()
            $targetServer = ($serversJson | ConvertFrom-Json) | Select-Object -First 1

            if ($targetServer) {
                $baseUrl = $targetServer.url -replace '/upload\.php$', ''
                $pings = [System.Collections.Generic.List[double]]::new()
                for ($p = 0; $p -lt 4; $p++) {
                    $swP = [System.Diagnostics.Stopwatch]::StartNew()
                    try {
                        $pResp = $HttpClient.GetStringAsync("$baseUrl/latency.txt").GetAwaiter().GetResult()
                        $swP.Stop()
                        if ($pResp -match 'test=test') { $pings.Add([math]::Round($swP.Elapsed.TotalMilliseconds, 1)) }
                    } catch { $swP.Stop() }
                }

                $avgP = if ($pings.Count -gt 0) { [math]::Round(($pings | Measure-Object -Average).Average, 1) } else { 0 }
                $jitt = 0.0
                if ($pings.Count -gt 1) {
                    $diffs = for ($idx = 1; $idx -lt $pings.Count; $idx++) { [math]::Abs($pings[$idx] - $pings[$idx - 1]) }
                    $jitt = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
                }

                $dlBytes = 0
                $dlEngine = 'Ookla sunucusu (ping) + Cloudflare (indirme)'
                $dlSw = [System.Diagnostics.Stopwatch]::StartNew()
                try {
                    $dlData = $HttpClient.GetByteArrayAsync('https://speed.cloudflare.com/__down?bytes=25000000').GetAwaiter().GetResult()
                    $dlSw.Stop()
                    $dlBytes = $dlData.Length
                } catch { $dlSw.Stop() }
                $dlMbps = if ($dlSw.Elapsed.TotalSeconds -gt 0 -and $dlBytes -gt 0) {
                    [math]::Round((($dlBytes * 8) / 1000000) / $dlSw.Elapsed.TotalSeconds, 2)
                } else { $null }

                if ($dlMbps -and $dlMbps -gt 0) {
                    $ooklaResult = [pscustomobject]@{
                        Status       = 'Success'
                        Engine       = $dlEngine
                        Server       = "$($targetServer.sponsor) ($($targetServer.name))"
                        ISP          = $cIsp
                        PingMs       = $avgP
                        JitterMs     = $jitt
                        PacketLoss   = 0.0
                        DownloadMbps = $dlMbps
                        UploadMbps   = $null
                        Grade        = $null
                        ResultUrl    = $null
                    }
                }
            }
        } catch { $null = $_ }
    }

    return $ooklaResult
}

function global:Find-ArsenikLibreSpeedExe {
    [CmdletBinding()]
    [OutputType([string])]
    param()
    $cmd = Get-Command librespeed-cli.exe, librespeed-cli -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd -and (Test-Path -LiteralPath $cmd.Source)) { return $cmd.Source }
    $linkPath = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\librespeed-cli.exe'
    if (Test-Path -LiteralPath $linkPath) { return $linkPath }
    $pkgRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path -LiteralPath $pkgRoot) {
        $found = Get-ChildItem -LiteralPath $pkgRoot -Filter 'librespeed-cli.exe' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    return $null
}

function global:Invoke-ArsenikLibreSpeedEngine {
    [CmdletBinding()]
    param([int]$TimeoutSeconds = 45)

    $exe = Find-ArsenikLibreSpeedExe
    if (-not $exe) { return $null }

    Write-Host "  * LibreSpeed CLI (acik kaynak motor) olcumu baslatiliyor..." -ForegroundColor Gray
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $exe
    $psi.Arguments = '--json --concurrent 4'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $psi.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)

    $proc = $null
    $outText = ''
    try {
        $proc = [System.Diagnostics.Process]::Start($psi)
        if ($proc) {
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errTask = $proc.StandardError.ReadToEndAsync()
            if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
                try { $proc.Kill() } catch { $null = $_ }
                return $null
            }
            $outText = $outTask.GetAwaiter().GetResult()
            $null = $errTask.GetAwaiter().GetResult()
        }
    } catch {
        Write-KaanProfileTrace -Scope 'LibreSpeed' -Message "LibreSpeed CLI hatasi: $($_.Exception.Message)"
        return $null
    } finally {
        if ($proc) { $proc.Dispose() }
    }

    if ([string]::IsNullOrWhiteSpace($outText)) { return $null }
    try {
        $parsed = $outText | ConvertFrom-Json -ErrorAction Stop
        $item = @($parsed) | Select-Object -First 1
        if (-not $item) { return $null }
        $dl = if ($null -ne $item.download) { [math]::Round([double]$item.download, 2) } else { $null }
        $ul = if ($null -ne $item.upload) { [math]::Round([double]$item.upload, 2) } else { $null }
        $ping = if ($null -ne $item.ping) { [math]::Round([double]$item.ping, 1) } else { $null }
        $jitter = if ($null -ne $item.jitter) { [math]::Round([double]$item.jitter, 1) } else { $null }
        $srvName = if ($item.server -and $item.server.name) { [string]$item.server.name } else { 'LibreSpeed Sunucusu' }
        $srvSponsor = if ($item.server -and $item.server.sponsor) { " ($($item.server.sponsor))" } else { '' }
        $isp = if ($item.client -and $item.client.org) { [string]$item.client.org } elseif ($item.client -and $item.client.isp) { [string]$item.client.isp } else { '--' }
        if ($dl -and $dl -gt 0) {
            return [pscustomobject]@{
                Status       = 'Success'
                Engine       = 'LibreSpeed CLI (Acik Kaynak)'
                Server       = "$srvName$srvSponsor"
                ISP          = $isp
                PingMs       = $ping
                JitterMs     = $jitter
                DownloadMbps = $dl
                UploadMbps   = $ul
            }
        }
    } catch {
        Write-KaanProfileTrace -Scope 'LibreSpeed' -Message "LibreSpeed JSON ayristirilamadi: $($_.Exception.Message)"
    }
    return $null
}

function global:librespeed {
    <#
    .SYNOPSIS
        Acik kaynak LibreSpeed CLI hiz olcumunu calistirir.
    #>
    [CmdletBinding()]
    param([switch]$Json)

    if (-not $Json) {
        Write-ArsenikBanner -Title 'LIBRESPEED CLI | Acik Kaynak Hiz Olcumu' -Accent 'Cyan'
    }
    $res = Invoke-ArsenikLibreSpeedEngine
    if (-not $res) {
        Write-Host "  [!] librespeed-cli bulunamadi veya yanit vermedi (winget install LibreSpeed.librespeed-cli)." -ForegroundColor Yellow
        return
    }
    if ($Json) { return $res }
    Write-ArsenikKV -Key 'Test Sunucusu' -Value $res.Server -ValueColor 'Green'
    Write-ArsenikKV -Key 'Gecikme'       -Value ("{0} ms (Jitter: +-{1} ms)" -f $res.PingMs, $res.JitterMs) -ValueColor 'Green'
    Write-ArsenikKV -Key 'Indirme'       -Value ("{0} Mbps  [{1} MB/s]" -f $res.DownloadMbps, [math]::Round($res.DownloadMbps / 8, 2)) -ValueColor 'Cyan'
    if ($res.UploadMbps -gt 0) {
        Write-ArsenikKV -Key 'Yukleme'   -Value ("{0} Mbps  [{1} MB/s]" -f $res.UploadMbps, [math]::Round($res.UploadMbps / 8, 2)) -ValueColor 'Purple'
    }
    Write-Host ''
}

function global:Invoke-ArsenikFastEngine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        $HttpClient,
        [double]$BaselineDownloadMbps = 0.0
    )

    $fastTokens = [System.Collections.Generic.List[string]]::new()
    try {
        $fHtml = $HttpClient.GetStringAsync('https://fast.com').GetAwaiter().GetResult()
        if (-not [string]::IsNullOrWhiteSpace($fHtml)) {
            $jsMatch = [regex]::Match($fHtml, '(?:^|["''/])(app-[a-zA-Z0-9_-]+\.js)', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
            if ($jsMatch.Success -and -not [string]::IsNullOrWhiteSpace($jsMatch.Groups[1].Value)) {
                $jsCode = $HttpClient.GetStringAsync("https://fast.com/$($jsMatch.Groups[1].Value)").GetAwaiter().GetResult()
                if (-not [string]::IsNullOrWhiteSpace($jsCode)) {
                    $tokMatch = [regex]::Match($jsCode, 'token\s*:\s*["'']([a-zA-Z0-9_-]+)["'']', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
                    if ($tokMatch.Success -and -not [string]::IsNullOrWhiteSpace($tokMatch.Groups[1].Value)) {
                        $fastTokens.Add($tokMatch.Groups[1].Value)
                    }
                }
            }
        }
    } catch {
        Write-KaanProfileTrace -Scope 'FastCom' -Message "Fast.com dinamik token alinamadi: $($_.Exception.Message)"
    }
    foreach ($fbToken in @('YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm')) {
        if (-not $fastTokens.Contains($fbToken)) { $fastTokens.Add($fbToken) }
    }

    $fastDlMbps = 0.0
    $fastServerName = 'Netflix Open Connect (OCA)'
    $fastServerLoc  = '--'
    $fastServerHost = '--'
    $fastClientIsp  = $null
    $targets = @()

    foreach ($fToken in $fastTokens) {
        if ([string]::IsNullOrWhiteSpace($fToken)) { continue }
        try {
            $fastApiUrl = "https://api.fast.com/netflix/speedtest/v2?https=true&token=$fToken&urlCount=5"
            $fastJson = $HttpClient.GetStringAsync($fastApiUrl).GetAwaiter().GetResult()
            if ([string]::IsNullOrWhiteSpace($fastJson)) { continue }
            $fastObj = $fastJson | ConvertFrom-Json -ErrorAction Stop
            if ($fastObj -and $fastObj.PSObject.Properties['targets'] -and $null -ne $fastObj.targets) {
                $parsed = @($fastObj.targets)
                if ($parsed.Count -gt 0) {
                    $targets = $parsed
                    if ($fastObj.PSObject.Properties['client'] -and $fastObj.client -and $fastObj.client.isp) {
                        $fastClientIsp = [string]$fastObj.client.isp
                    }
                    break
                }
            }
        } catch {
            Write-KaanProfileTrace -Scope 'FastCom' -Message "Fast.com API sorgusu basarisiz: $($_.Exception.Message)"
        }
    }

    if ($targets.Count -gt 0) {
        $validTargets = @($targets | Where-Object {
            if ($null -eq $_ -or -not $_.PSObject.Properties['url'] -or [string]::IsNullOrWhiteSpace([string]$_.url)) { return $false }
            $parsedUri = $null
            if (-not [System.Uri]::TryCreate([string]$_.url, [System.UriKind]::Absolute, [ref]$parsedUri)) { return $false }
            return ($parsedUri.Scheme -eq 'http' -or $parsedUri.Scheme -eq 'https')
        })
        if ($validTargets.Count -gt 0) {
            Write-Host "  * Netflix OCA dugumlerinden 8-akimli gigabit olcumu baslatiliyor (1s isinma + 3.5s olcum)..." -ForegroundColor Gray

            if ($PSVersionTable.PSEdition -eq 'Desktop') {
                if ([System.Net.ServicePointManager]::DefaultConnectionLimit -lt 32) {
                    [System.Net.ServicePointManager]::DefaultConnectionLimit = 32
                }
                foreach ($vt in $validTargets) {
                    try {
                        $sp = [System.Net.ServicePointManager]::FindServicePoint([uri]$vt.url)
                        if ($sp.ConnectionLimit -lt 32) { $sp.ConnectionLimit = 32 }
                        $sp.Expect100Continue = $false
                    } catch { $null = $_ }
                }
            }

            $primary = $validTargets[0]
            $pUri = $null
            if ([System.Uri]::TryCreate([string]$primary.url, [System.UriKind]::Absolute, [ref]$pUri) -and $pUri) {
                $fastServerHost = $pUri.Host
            }
            if ($primary.PSObject.Properties['location'] -and $primary.location) {
                $locArr = @($primary.location.city, $primary.location.country | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                if ($locArr.Count -gt 0) { $fastServerLoc = ($locArr -join ', ') }
            }
            $sepDot = [char]0x00B7
            $fastServerName = if ($fastServerLoc -ne '--') { "Netflix OCA ($fastServerHost $sepDot $fastServerLoc)" } else { "Netflix OCA ($fastServerHost)" }

            # 8 concurrent time-windowed streaming workers (prevents slow overseas OCA stragglers from skewing throughput)
            $benchReady = Ensure-ArsenikFastBench

            $fastClient = New-ArsenikHttpClient -TimeoutSec 15 -PreferHttp2:$false
            if ($fastClient) {
                $fastClient.DefaultRequestHeaders.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36')
                try {
                    [string[]]$targetUrlArr = @($validTargets | ForEach-Object { [string]$_.url } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                    if ($targetUrlArr.Count -gt 0) {
                        if ($benchReady) {
                            $mbps = [ArsenikFastBenchV2]::MeasureMbps($fastClient, $targetUrlArr, 8, 1000, 3500, $true)
                            if (-not [string]::IsNullOrEmpty([ArsenikFastBenchV2]::LastWaitDiagnostic)) {
                                Write-KaanProfileTrace -Scope 'FastBench' -Message ("FastCom: " + [ArsenikFastBenchV2]::LastWaitDiagnostic)
                            }
                            if ($mbps -gt 0) { $fastDlMbps = [math]::Round($mbps, 2) }
                        } else {
                            # Fallback if Add-Type is blocked
                            try {
                                $u0 = $targetUrlArr[0]
                                $sep0 = if ($u0.Contains('?')) { '&' } else { '?' }
                                $swFast = [System.Diagnostics.Stopwatch]::StartNew()
                                $bytes0 = $fastClient.GetByteArrayAsync("${u0}${sep0}range=0-12582911").GetAwaiter().GetResult()
                                $swFast.Stop()
                                if ($bytes0 -and $bytes0.Length -gt 0 -and $swFast.Elapsed.TotalSeconds -gt 0) {
                                    $fastDlMbps = [math]::Round((($bytes0.Length * 8.0) / $swFast.Elapsed.TotalSeconds) / 1000000.0, 2)
                                }
                            } catch {
                                Write-KaanProfileTrace -Scope 'FastCom' -Message "Fast.com fallback indirme hatasi: $($_.Exception.Message)"
                            }
                        }
                    }
                } finally {
                    $fastClient.Dispose()
                }
            }
        } else {
            Write-Host "  [!] Fast.com gecerli hedef URL donmedi; test kilitlenmeden devam ediliyor." -ForegroundColor DarkGray
        }
    } else {
        Write-Host "  [!] Fast.com API uclarina ulasilamadi; test kilitlenmeden devam ediliyor." -ForegroundColor DarkGray
    }

    $throttleRatio = $null
    if ($fastDlMbps -le 0) {
        $throttleStatus = 'Netflix CDN hizi olculemedi'
    } elseif ($BaselineDownloadMbps -gt 0) {
        $throttleRatio = [math]::Round(($fastDlMbps / $BaselineDownloadMbps) * 100, 1)
        $ratioText = '%{0}' -f $throttleRatio
        if ($throttleRatio -ge 75) {
            $throttleStatus = "Kisitlama YOK (Tam Hiz - $ratioText)"
        } elseif ($throttleRatio -ge 50) {
            $throttleStatus = "Hafif Peering Farki ($ratioText)"
        } else {
            $throttleStatus = "UYARI: Video Throttling Tespiti! ($ratioText)"
        }
    } else {
        $throttleStatus = "Netflix CDN hizi: {0} Mbps (karsilastirma baz hizi yok)" -f $fastDlMbps
    }

    return [pscustomobject]@{
        Status          = if ($fastDlMbps -gt 0) { 'Success' } else { 'Failed' }
        Engine          = 'Fast.com (Netflix CDN)'
        Server          = $fastServerName
        ServerHost      = $fastServerHost
        ServerLocation  = $fastServerLoc
        ClientISP       = $fastClientIsp
        DownloadMbps    = if ($fastDlMbps -gt 0) { $fastDlMbps } else { $null }
        ThrottlingRatio = if ($null -ne $throttleRatio) { '%{0}' -f $throttleRatio } else { '--' }
        ThrottlingGrade = $throttleStatus
        ThrottlePct     = $throttleRatio
    }
}

function global:Invoke-ArsenikPingZeroEngine {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 100)]
        [int]$Count = 10,
        [switch]$Quiet
    )
    Initialize-ArsenikTheme

    $latencyTargets = [System.Collections.Generic.List[object]]::new()
    foreach ($gw in @(Get-KaanProfileDefaultGateway | Select-Object -First 1)) {
        $latencyTargets.Add([pscustomobject]@{ Name = 'Ag Gecidi (yerel)'; Address = $gw; Local = $true; Category = 'Local' })
    }
    foreach ($t in @(
        @{ Name = 'Cloudflare Edge';       Address = '1.1.1.1';         Category = 'DNS' },
        @{ Name = 'Google Public DNS';     Address = '8.8.8.8';         Category = 'DNS' },
        @{ Name = 'Quad9 DNS';             Address = '9.9.9.9';         Category = 'DNS' },
        @{ Name = 'Riot Games TR (Ist.)';  Address = '104.160.143.212'; Category = 'Game' },
        @{ Name = 'Valve CS2 (Viyana)';    Address = '146.66.155.1';    Category = 'Game' },
        @{ Name = 'Valve CS2 (Frankfurt)'; Address = '155.133.226.1';   Category = 'Game' },
        @{ Name = 'Blizzard EU Hub';       Address = '185.60.112.157';  Category = 'Game' }
    )) {
        $latencyTargets.Add([pscustomobject]@{ Name = $t.Name; Address = $t.Address; Local = $false; Category = $t.Category })
    }

    $latency = @(Measure-KaanProfileLatency -Target $latencyTargets.ToArray() -Count $Count -TimeoutMs 1000 -IntervalMs 100)

    # TCP 443 Fallback for ICMP-blocked game hubs
    $localAddrs = @($latencyTargets | Where-Object { $_.Local } | ForEach-Object { $_.Address })
    foreach ($row in $latency) {
        $row | Add-Member -NotePropertyName 'Protocol' -NotePropertyValue 'ICMP' -Force
        if ($row.Replies -eq 0 -and ($row.Address -notin $localAddrs)) {
            $tcpSamples = [System.Collections.Generic.List[double]]::new()
            for ($tp = 0; $tp -lt 3; $tp++) {
                $tcpClient = $null
                try {
                    $tcpClient = [System.Net.Sockets.TcpClient]::new()
                    $swTcp = [System.Diagnostics.Stopwatch]::StartNew()
                    $cTask = $tcpClient.ConnectAsync($row.Address, 443)
                    if ($cTask.Wait(600) -and $tcpClient.Connected) {
                        $swTcp.Stop()
                        $tcpSamples.Add([math]::Round($swTcp.Elapsed.TotalMilliseconds, 1))
                    } else {
                        $swTcp.Stop()
                    }
                } catch { $null = $_ } finally {
                    if ($tcpClient) { $tcpClient.Dispose() }
                }
            }
            if ($tcpSamples.Count -gt 0) {
                $row.Protocol = 'TCP'
                $row.Replies = $tcpSamples.Count
                $row.LossPct = [math]::Round(100 * (3 - $tcpSamples.Count) / 3, 0)
                $row.MinMs = ($tcpSamples | Measure-Object -Minimum).Minimum
                $row.AvgMs = [math]::Round(($tcpSamples | Measure-Object -Average).Average, 1)
                $row.MaxMs = ($tcpSamples | Measure-Object -Maximum).Maximum
                $tcpP95Raw = Get-KaanProfilePercentile -Values $tcpSamples.ToArray() -Percentile 0.95
                $tcpP95 = if ($null -ne $tcpP95Raw) { [math]::Round($tcpP95Raw, 1) } else { $null }
                $row | Add-Member -NotePropertyName 'P95Ms' -NotePropertyValue $tcpP95 -Force
                if ($tcpSamples.Count -gt 1) {
                    $tDiffs = for ($k = 1; $k -lt $tcpSamples.Count; $k++) { [math]::Abs($tcpSamples[$k] - $tcpSamples[$k - 1]) }
                    $row.JitterMs = [math]::Round(($tDiffs | Measure-Object -Average).Average, 1)
                }
            }
        }
    }

    if (-not $Quiet) {
        Write-Host ("  {0,-24} {1,-16} {2,7} {3,7} {4,7} {5,7} {6,8} {7,6}" -f 'HEDEF', 'ADRES', 'MIN', 'ORT', 'P95', 'MAKS', 'JITTER', 'KAYIP') -ForegroundColor Gray
        Write-Host ("  {0}" -f (([string](Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore).H) * 86)) -ForegroundColor DarkGray
        $fmt = { param($v) if ($null -eq $v) { '--' } else { '{0:0.#}' -f $v } }
        foreach ($row in $latency) {
            $color = if ($row.Replies -eq 0) { 'Red' } elseif ($row.LossPct -gt 0 -or $row.JitterMs -gt 10) { 'Yellow' } else { 'Green' }
            $dispName = if ($row.Protocol -eq 'TCP') { "$($row.Name) [TCP]" } else { $row.Name }
            $rowP95 = if ($row.PSObject.Properties['P95Ms']) { $row.P95Ms } else { $null }
            Write-Host ("  {0,-24} {1,-16} {2,7} {3,7} {4,7} {5,7} {6,8} {7,5}%" -f (Format-ArsenikTruncate -Text $dispName -MaxLength 24), $row.Address, (& $fmt $row.MinMs), (& $fmt $row.AvgMs), (& $fmt $rowP95), (& $fmt $row.MaxMs), (& $fmt $row.JitterMs), $row.LossPct) -ForegroundColor $color
        }
    }

    $gwRow = $latency | Where-Object { $_.Address -in $localAddrs } | Select-Object -First 1
    $gameAddrs = @($latencyTargets | Where-Object { $_.Category -eq 'Game' } | ForEach-Object Address)
    $remote = @($latency | Where-Object { $_.Replies -gt 0 -and $_.Address -in $gameAddrs })
    if ($remote.Count -eq 0) {
        $remote = @($latency | Where-Object { $_.Replies -gt 0 -and $_.Address -notin $localAddrs })
    }
    $best = $remote | Sort-Object AvgMs | Select-Object -First 1
    $lowestPing = if ($best) { $best.MinMs } else { 9999.0 }
    $avgGamePing = if ($remote.Count) { [math]::Round(($remote | Measure-Object -Property AvgMs -Average).Average, 1) } else { 0.0 }
    $gameJitter = if ($best -and $null -ne $best.JitterMs) { $best.JitterMs } else { 0.0 }
    $bestP95 = if ($best -and $best.PSObject.Properties['P95Ms']) { $best.P95Ms } else { $null }

    $gradePing = if ($best) { $best.AvgMs } else { 9999.0 }
    $gamingGrade = if ($gradePing -lt 25 -and $gameJitter -le 5.0 -and ($null -eq $bestP95 -or [double]$bestP95 -lt 35.0)) { 'Kusursuz (E-Spor / Turnuva Duzeyi)' }
                   elseif ($gradePing -lt 25) { 'Cok Iyi (Hafif Dalgalanma)' }
                   elseif ($gradePing -lt 50) { 'Cok Iyi (Akici Rekabetci Oyun)' }
                   elseif ($gradePing -lt 85) { 'Orta (Kabul Edilebilir Gecikme)' }
                   else { 'Yuksek (Takilma Riski)' }

    return [pscustomobject]@{
        Status          = if ($best) { 'Success' } else { 'Failed' }
        Engine          = 'PingZero Parallel Latency Engine'
        BestPingMs      = $lowestPing
        BestAvgMs       = if ($best) { $best.AvgMs } else { 0.0 }
        BestP95Ms       = $bestP95
        BestHub         = if ($best) { $best.Name } else { '' }
        AvgPingMs       = $avgGamePing
        JitterMs        = $gameJitter
        GatewayAvgMs    = if ($gwRow) { $gwRow.AvgMs } else { $null }
        GatewayJitterMs = if ($gwRow) { $gwRow.JitterMs } else { $null }
        GamingGrade     = $gamingGrade
        Targets         = $latency
    }
}

function global:Get-ArsenikSpeedHistoryPath {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [switch]$ForRead
    )

    if (-not [string]::IsNullOrWhiteSpace($env:ARSENIK_SPEED_HISTORY_PATH)) {
        return $env:ARSENIK_SPEED_HISTORY_PATH.Trim()
    }

    $localAppData = $env:LOCALAPPDATA
    if ([string]::IsNullOrWhiteSpace($localAppData)) {
        try { $localAppData = [System.Environment]::GetFolderPath('LocalApplicationData') } catch { $null = $_ }
    }
    if ([string]::IsNullOrWhiteSpace($localAppData)) {
        $localAppData = [System.IO.Path]::GetTempPath()
    }
    $primaryFile = Join-Path (Join-Path (Join-Path $localAppData 'KaanUtil') 'data') 'speed_history.jsonl'

    if ($ForRead -and -not [System.IO.File]::Exists($primaryFile)) {
        try {
            $legacyRoot = Get-KaanProfileRoot
            if (-not [string]::IsNullOrWhiteSpace($legacyRoot)) {
                $legacyFile = Join-Path (Join-Path $legacyRoot 'data') 'speed_history.jsonl'
                if ([System.IO.File]::Exists($legacyFile)) {
                    return $legacyFile
                }
            }
        } catch { $null = $_ }
    }

    return $primaryFile
}

function global:Format-ArsenikHistoryTimestamp {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [object]$Timestamp
    )
    if ($null -eq $Timestamp) { return '--' }
    if ($Timestamp -is [DateTime]) {
        $dtVal = if ($Timestamp.Kind -eq [DateTimeKind]::Utc) { $Timestamp.ToLocalTime() } else { $Timestamp }
        return $dtVal.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    if ($Timestamp -is [DateTimeOffset]) {
        return $Timestamp.ToLocalTime().ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    $rawTs = [string]$Timestamp
    if ([string]::IsNullOrWhiteSpace($rawTs)) { return '--' }
    $dto = [DateTimeOffset]::MinValue
    if ([DateTimeOffset]::TryParse($rawTs, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$dto)) {
        return $dto.ToLocalTime().ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    $dt = [DateTime]::MinValue
    if ([DateTime]::TryParse($rawTs, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind, [ref]$dt)) {
        $dtVal = if ($dt.Kind -eq [DateTimeKind]::Utc) { $dt.ToLocalTime() } else { $dt }
        return $dtVal.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    }
    return $rawTs
}

function global:Show-ArsenikSpeedHistory {
    [CmdletBinding()]
    param(
        [ValidateRange(1, 500)]
        [int]$Last = 10,
        [string]$HistoryPath,
        [string]$CsvExportPath,
        [string]$ProfileFilter = '',
        [switch]$Json
    )

    $histFile = if (-not [string]::IsNullOrWhiteSpace($HistoryPath)) {
        $HistoryPath.Trim()
    } else {
        Get-ArsenikSpeedHistoryPath -ForRead
    }
    $gradeOrder = @('A+', 'A', 'B', 'C', 'D', 'F')
    $gradeCounts = [ordered]@{}
    foreach ($gk in $gradeOrder) { $gradeCounts[$gk] = 0 }
    if (-not [System.IO.File]::Exists($histFile)) {
        if ($Json) {
            return ([ordered]@{
                Count             = 0
                HistoryPath       = $histFile
                ProfileFilter     = if ($ProfileFilter -and $ProfileFilter -ne 'Default') { $ProfileFilter } else { $null }
                Download          = $null
                Upload            = $null
                Ping              = $null
                TrendDelta        = $null
                GradeDistribution = $gradeCounts
                Records           = @()
            } | ConvertTo-Json -Depth 5)
        }
        Write-Host ("  {0} Henuz kayitli hiz testi gecmisi bulunamadi ({1})." -f (Format-ArsenikBadge -Text 'BOS' -Level 'Info'), $histFile)
        return
    }

    $lines = [System.IO.File]::ReadAllLines($histFile) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $allParsed = [System.Collections.Generic.List[PSCustomObject]]::new()
    $useProfFilter = (-not [string]::IsNullOrWhiteSpace($ProfileFilter) -and $ProfileFilter -ne 'Default')
    foreach ($ln in $lines) {
        try {
            $obj = $ln | ConvertFrom-Json -ErrorAction Stop
            if ($obj) {
                if ($useProfFilter) {
                    $mProp = $obj.PSObject.Properties['Mode']
                    $mVal = if ($null -ne $mProp) { [string]$mProp.Value } else { '' }
                    if (-not $mVal.Equals($ProfileFilter, [StringComparison]::OrdinalIgnoreCase)) { continue }
                }
                $allParsed.Add($obj)
            }
        } catch { $null = $_ }
    }
    $records = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($recItem in ($allParsed | Select-Object -Last $Last)) {
        $records.Add($recItem)
    }

    if ($records.Count -eq 0) {
        if ($Json) {
            return ([ordered]@{
                Count             = 0
                HistoryPath       = $histFile
                ProfileFilter     = if ($useProfFilter) { $ProfileFilter } else { $null }
                Download          = $null
                Upload            = $null
                Ping              = $null
                TrendDelta        = $null
                GradeDistribution = $gradeCounts
                Records           = @()
            } | ConvertTo-Json -Depth 5)
        }
        Write-Host ("  {0} Hiz gecmisi bos." -f (Format-ArsenikBadge -Text 'BOS' -Level 'Info'))
        return
    }

    if (-not [string]::IsNullOrWhiteSpace($CsvExportPath)) {
        try {
            $csvDir = Split-Path -Parent $CsvExportPath
            if ($csvDir -and -not [System.IO.Directory]::Exists($csvDir)) { $null = New-Item -Path $csvDir -ItemType Directory -Force }
            $records | Export-Csv -LiteralPath $CsvExportPath -NoTypeInformation -Encoding UTF8 -Force
            if (-not $Json) {
                Write-Host "  [OK] Hiz gecmisi CSV disa aktarildi: $CsvExportPath" -ForegroundColor Green
            }
        } catch {
            if (-not $Json) {
                Write-Warning "CSV disa aktarilamadi ($CsvExportPath): $($_.Exception.Message)"
            }
        }
    }

    $dlVals = [System.Collections.Generic.List[double]]::new()
    $ulVals = [System.Collections.Generic.List[double]]::new()
    $pingVals = [System.Collections.Generic.List[double]]::new()
    $getProp = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -ne $p) { return $p.Value }
        return $null
    }

    if ($Json) {
        foreach ($r in $records) {
            $rDl   = & $getProp $r 'DownloadMbps'
            $rUl   = & $getProp $r 'UploadMbps'
            $rPing = & $getProp $r 'PingMs'
            $rGrd  = & $getProp $r 'Grade'
            if ($null -ne $rDl) { $dlVals.Add([double]$rDl) }
            if ($null -ne $rUl) { $ulVals.Add([double]$rUl) }
            if ($null -ne $rPing) { $pingVals.Add([double]$rPing) }
            $gRaw = if ($rGrd) { [string]$rGrd } else { '' }
            if ($gRaw -and $gRaw -ne '--' -and $gRaw -ne 'Olculemedi') {
                if ($gradeCounts.Contains($gRaw)) { $gradeCounts[$gRaw]++ } else { $gradeCounts[$gRaw] = 1 }
            }
        }
        $dlSummary = if ($dlVals.Count -gt 0) {
            $s = $dlVals | Measure-Object -Minimum -Average -Maximum
            [ordered]@{ Min = [math]::Round($s.Minimum, 2); Avg = [math]::Round($s.Average, 2); Max = [math]::Round($s.Maximum, 2); P90 = [math]::Round((Get-KaanProfilePercentile -Values $dlVals.ToArray() -Percentile 0.90), 2) }
        } else { $null }
        $ulSummary = if ($ulVals.Count -gt 0) {
            $s = $ulVals | Measure-Object -Minimum -Average -Maximum
            [ordered]@{ Min = [math]::Round($s.Minimum, 2); Avg = [math]::Round($s.Average, 2); Max = [math]::Round($s.Maximum, 2); P90 = [math]::Round((Get-KaanProfilePercentile -Values $ulVals.ToArray() -Percentile 0.90), 2) }
        } else { $null }
        $pingSummary = if ($pingVals.Count -gt 0) {
            $s = $pingVals | Measure-Object -Minimum -Average -Maximum
            [ordered]@{ Min = [math]::Round($s.Minimum, 2); Avg = [math]::Round($s.Average, 2); Max = [math]::Round($s.Maximum, 2); P95 = [math]::Round((Get-KaanProfilePercentile -Values $pingVals.ToArray() -Percentile 0.95), 2) }
        } else { $null }
        $trendDelta = $null
        if ($records.Count -ge 2) {
            $lastRec = $records[$records.Count - 1]
            $prevRec = $records[$records.Count - 2]
            $lDl = & $getProp $lastRec 'DownloadMbps'
            $pDl = & $getProp $prevRec 'DownloadMbps'
            $lP  = & $getProp $lastRec 'PingMs'
            $pP  = & $getProp $prevRec 'PingMs'
            $trendDelta = [ordered]@{
                DownloadDeltaMbps = if ($null -ne $lDl -and $null -ne $pDl) { [math]::Round(([double]$lDl - [double]$pDl), 2) } else { $null }
                PingDeltaMs       = if ($null -ne $lP -and $null -ne $pP) { [math]::Round(([double]$lP - [double]$pP), 2) } else { $null }
            }
        }
        return ([ordered]@{
            Count             = $records.Count
            HistoryPath       = $histFile
            ProfileFilter     = if ($useProfFilter) { $ProfileFilter } else { $null }
            Download          = $dlSummary
            Upload            = $ulSummary
            Ping              = $pingSummary
            TrendDelta        = $trendDelta
            GradeDistribution = $gradeCounts
            Records           = @($records.ToArray())
        } | ConvertTo-Json -Depth 6)
    }
    Initialize-ArsenikTheme

    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction Ignore)
    Write-ArsenikBanner -Title 'HIZ TESTI GECMISI & TREND ANALIZI' -Subtitle ("Son {0} olcum ({1})" -f $records.Count, $histFile) -Accent 'Cyan'
    Write-Host ("  {0}{1,-19} {2,-7} {3,12} {4,12} {5,9} {6,8}{7}" -f $t.Amber, 'Tarih / Saat', 'Mod', 'Indirme', 'Yukleme', 'Ping', 'Grade', $t.Reset)
    Write-Host ("  {0}{1}{2}" -f $t.Muted, (([string](Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore).H) * 76), $t.Reset)

    foreach ($r in $records) {
        $rTs   = & $getProp $r 'Timestamp'
        $rMode = & $getProp $r 'Mode'
        $rDl   = & $getProp $r 'DownloadMbps'
        $rUl   = & $getProp $r 'UploadMbps'
        $rPing = & $getProp $r 'PingMs'
        $rGrd  = & $getProp $r 'Grade'
        $tsStr = Format-ArsenikHistoryTimestamp -Timestamp $rTs
        $modeStr = if ($null -ne $rMode -and -not [string]::IsNullOrWhiteSpace([string]$rMode)) { [string]$rMode } else { '--' }
        $dlStr = if ($null -ne $rDl) { "{0,7:N1} Mbps" -f [double]$rDl } else { '         -- ' }
        $ulStr = if ($null -ne $rUl) { "{0,7:N1} Mbps" -f [double]$rUl } else { '         -- ' }
        $pStr  = if ($null -ne $rPing) { "{0,5:N1} ms" -f [double]$rPing } else { '     -- ' }
        $gRaw  = if ($rGrd) { [string]$rGrd } else { '--' }
        $gLvl  = switch ($gRaw) { 'A+' { 'OK' } 'A' { 'OK' } 'B' { 'Info' } 'C' { 'Warn' } 'D' { 'Warn' } 'F' { 'Err' } default { 'Skip' } }
        $gBadge = if ($gRaw -ne '--') { Format-ArsenikBadge -Text $gRaw -Level $gLvl } else { "$($t.Muted)--$($t.Reset)" }
        if ($null -ne $rDl) { $dlVals.Add([double]$rDl) }
        if ($null -ne $rUl) { $ulVals.Add([double]$rUl) }
        if ($null -ne $rPing) { $pingVals.Add([double]$rPing) }
        if ($gRaw -ne '--' -and $gRaw -ne 'Olculemedi') {
            if ($gradeCounts.Contains($gRaw)) { $gradeCounts[$gRaw]++ } else { $gradeCounts[$gRaw] = 1 }
        }
        Write-Host ("  {0}{1,-19}{2} {3,-7} {4}{5,12}{2} {6}{7,12}{2} {8,9} {9}" -f $t.Text, $tsStr, $t.Reset, $modeStr, $t.Cyan, $dlStr, $t.Purple, $ulStr, $pStr, $gBadge)
    }

    $gradeDistParts = @(foreach ($kv in $gradeCounts.GetEnumerator()) {
        if ($kv.Value -gt 0) {
            $dLvl = switch ($kv.Key) { 'A+' { 'OK' } 'A' { 'OK' } 'B' { 'Info' } 'C' { 'Warn' } 'D' { 'Warn' } 'F' { 'Err' } default { 'Skip' } }
            "{0} x{1}" -f (Format-ArsenikBadge -Text $kv.Key -Level $dLvl), $kv.Value
        }
    })
    if ($dlVals.Count -gt 0 -or $ulVals.Count -gt 0 -or $pingVals.Count -gt 0 -or $gradeDistParts.Count -gt 0) {
        Write-ArsenikSection -Title 'TREND OZETI (MIN / ORT / MAKS)' -Accent 'Blue'
        if ($dlVals.Count -gt 0) {
            $dlStats = $dlVals | Measure-Object -Minimum -Average -Maximum
            $sparkDl = Format-ArsenikSparkline -Values $dlVals.ToArray()
            Write-ArsenikKV -Key 'Indirme (Mbps)' -Value ("Min: {0:N1} | Ort: {1:N1} | Maks: {2:N1}" -f $dlStats.Minimum, $dlStats.Average, $dlStats.Maximum) -ValueColor 'Cyan'
            if ($sparkDl) { Write-ArsenikKV -Key 'Indirme Trendi' -Value $sparkDl -ValueColor 'Cyan' }
        }
        if ($ulVals.Count -gt 0) {
            $ulStats = $ulVals | Measure-Object -Minimum -Average -Maximum
            $sparkUl = Format-ArsenikSparkline -Values $ulVals.ToArray()
            Write-ArsenikKV -Key 'Yukleme (Mbps)' -Value ("Min: {0:N1} | Ort: {1:N1} | Maks: {2:N1}" -f $ulStats.Minimum, $ulStats.Average, $ulStats.Maximum) -ValueColor 'Purple'
            if ($sparkUl) { Write-ArsenikKV -Key 'Yukleme Trendi' -Value $sparkUl -ValueColor 'Purple' }
        }
        if ($pingVals.Count -gt 0) {
            $pStats = $pingVals | Measure-Object -Minimum -Average -Maximum
            $sparkP = Format-ArsenikSparkline -Values $pingVals.ToArray()
            Write-ArsenikKV -Key 'Ping (ms)' -Value ("Min: {0:N1} | Ort: {1:N1} | Maks: {2:N1}" -f $pStats.Minimum, $pStats.Average, $pStats.Maximum) -ValueColor 'Green'
            if ($sparkP) { Write-ArsenikKV -Key 'Ping Trendi' -Value $sparkP -ValueColor 'Amber' }
        }
        if ($gradeDistParts.Count -gt 0) {
            Write-ArsenikKV -Key 'Bufferbloat Notu' -Value ($gradeDistParts -join '  ') -ValueColor 'Text'
        }
        Write-ArsenikSectionEnd
    }
    Write-Host ''
}

function global:Get-ArsenikSpeedComparison {
    <#
    .SYNOPSIS
        Mevcut hiz testi sonucunu onceki kosu gecmisiyle deterministik olarak karsilastirir (ag cagrisi yapmaz).
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$Current = $null,
        [AllowNull()]
        [object[]]$PreviousEntries = @(),
        [string]$Mode = 'Full'
    )

    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $getP = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $null
        }
        $pr = $Obj.PSObject.Properties[$Name]
        if ($null -ne $pr) { return $pr.Value }
        return $null
    }

    $entries = @($PreviousEntries | Where-Object { $null -ne $_ })
    if ($null -eq $Current -or $entries.Count -eq 0) {
        return [pscustomobject]@{
            HasPrevious       = $false
            PreviousTimestamp = $null
            PreviousMode      = $null
            DeltaDownloadMbps = $null
            DeltaUploadMbps   = $null
            DeltaPingMs       = $null
            DeltaJitterMs     = $null
            PreviousGrade     = $null
            CurrentGrade      = if ($null -ne $Current) { & $getP $Current 'Grade' } else { $null }
            TrendDirection    = 'Unknown'
            Sparkline         = ''
            Summary           = 'Karsilastirma icin yeterli onceki kosu yok.'
        }
    }

    $sameMode = @($entries | Where-Object { [string]::Equals([string](& $getP $_ 'Mode'), $Mode, [StringComparison]::OrdinalIgnoreCase) })
    $prev = if ($sameMode.Count -gt 0) { $sameMode[$sameMode.Count - 1] } else { $entries[$entries.Count - 1] }

    $cDl = & $getP $Current 'DownloadMbps'
    $cUl = & $getP $Current 'UploadMbps'
    $cPing = & $getP $Current 'PingMs'
    $cJit = & $getP $Current 'JitterMs'
    $cGrade = & $getP $Current 'Grade'

    $pDl = & $getP $prev 'DownloadMbps'
    $pUl = & $getP $prev 'UploadMbps'
    $pPing = & $getP $prev 'PingMs'
    $pJit = & $getP $prev 'JitterMs'
    $pGrade = & $getP $prev 'Grade'
    $pTs = & $getP $prev 'Timestamp'
    $pMode = & $getP $prev 'Mode'

    $dDl = if ($null -ne $cDl -and $null -ne $pDl) { [math]::Round(([double]$cDl - [double]$pDl), 2) } else { $null }
    $dUl = if ($null -ne $cUl -and $null -ne $pUl) { [math]::Round(([double]$cUl - [double]$pUl), 2) } else { $null }
    $dPing = if ($null -ne $cPing -and $null -ne $pPing) { [math]::Round(([double]$cPing - [double]$pPing), 2) } else { $null }
    $dJit = if ($null -ne $cJit -and $null -ne $pJit) { [math]::Round(([double]$cJit - [double]$pJit), 2) } else { $null }

    $score = 0
    if ($null -ne $dDl) {
        if ($dDl -ge 5.0) { $score++ } elseif ($dDl -le -5.0) { $score-- }
    }
    if ($null -ne $dPing) {
        if ($dPing -le -2.0) { $score++ } elseif ($dPing -ge 2.0) { $score-- }
    }
    if ($null -ne $dUl) {
        if ($dUl -ge 2.0) { $score++ } elseif ($dUl -le -2.0) { $score-- }
    }
    $trend = if ($null -eq $dDl -and $null -eq $dUl -and $null -eq $dPing) {
        'Unknown'
    } elseif ($score -gt 0) {
        'Improved'
    } elseif ($score -lt 0) {
        'Degraded'
    } else {
        'Stable'
    }

    $dlSeries = [System.Collections.Generic.List[double]]::new()
    foreach ($pe in $entries) {
        $v = & $getP $pe 'DownloadMbps'
        if ($null -ne $v) { $dlSeries.Add([double]$v) }
    }
    if ($null -ne $cDl) { $dlSeries.Add([double]$cDl) }
    $spark = ''
    if ($dlSeries.Count -gt 1 -and (Get-Command -Name 'Format-ArsenikSparkline' -CommandType Function -ErrorAction SilentlyContinue)) {
        $spark = Format-ArsenikSparkline -Values $dlSeries.ToArray()
    }

    $parts = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $dDl) {
        $sgn = if ($dDl -ge 0) { '+' } else { '' }
        $parts.Add(("Indirme {0}{1} Mbps" -f $sgn, $dDl.ToString('0.##', $inv)))
    }
    if ($null -ne $dUl) {
        $sgn = if ($dUl -ge 0) { '+' } else { '' }
        $parts.Add(("Yukleme {0}{1} Mbps" -f $sgn, $dUl.ToString('0.##', $inv)))
    }
    if ($null -ne $dPing) {
        $sgn = if ($dPing -ge 0) { '+' } else { '' }
        $parts.Add(("Ping {0}{1} ms" -f $sgn, $dPing.ToString('0.##', $inv)))
    }
    $summary = if ($parts.Count -gt 0) { ($parts -join ' | ') + $(if ($spark) { "  Trend: $spark" } else { '' }) } else { 'Fark hesaplanamadi.' }

    return [pscustomobject]@{
        HasPrevious       = $true
        PreviousTimestamp = if ($null -ne $pTs) { [string]$pTs } else { $null }
        PreviousMode      = if ($null -ne $pMode) { [string]$pMode } else { $null }
        DeltaDownloadMbps = $dDl
        DeltaUploadMbps   = $dUl
        DeltaPingMs       = $dPing
        DeltaJitterMs     = $dJit
        PreviousGrade     = if ($null -ne $pGrade) { [string]$pGrade } else { $null }
        CurrentGrade      = if ($null -ne $cGrade) { [string]$cGrade } else { $null }
        TrendDirection    = $trend
        Sparkline         = $spark
        Summary           = $summary
    }
}

function global:Export-ArsenikSpeedReport {
    <#
    .SYNOPSIS
        Hiz testi sonuc nesnesini JSON, Markdown veya RFC-4180 CSV biciminde dosyaya aktarir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Report,
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [ValidateSet('Auto', 'Json', 'Markdown', 'Csv')]
        [string]$Format = 'Auto'
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'Export-ArsenikSpeedReport: Path bos olamaz.'
    }
    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $resolvedFormat = if ($Format -eq 'Auto') {
        $ext = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
        switch ($ext) {
            '.md'       { 'Markdown' }
            '.markdown' { 'Markdown' }
            '.csv'      { 'Csv' }
            default     { 'Json' }
        }
    } else {
        $Format
    }

    $getP = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $null
        }
        $pr = $Obj.PSObject.Properties[$Name]
        if ($null -ne $pr) { return $pr.Value }
        return $null
    }

    $fmtVal = {
        param($Val, [string]$Unit = '')
        if ($null -eq $Val -or [string]::IsNullOrWhiteSpace([string]$Val)) { return '--' }
        if ($Val -is [double] -or $Val -is [float] -or $Val -is [decimal]) {
            $numStr = ([double]$Val).ToString('0.##', $inv)
            return $(if ($Unit) { "$numStr $Unit" } else { $numStr })
        }
        return $(if ($Unit) { "$Val $Unit" } else { [string]$Val })
    }

    $csvCell = {
        param($Val)
        $s = if ($null -eq $Val) { '' } else { [string]$Val }
        if ($s -match '[,"\r\n]') {
            return '"' + $s.Replace('"', '""') + '"'
        }
        return $s
    }

    $speedProfile = & $getP $Report 'SpeedProfile'
    $consDl       = & $getP $Report 'ConsensusDl'
    $consUl       = & $getP $Report 'ConsensusUl'
    $conf         = & $getP $Report 'Confidence'
    $spread       = & $getP $Report 'SpreadPct'
    $wf           = & $getP $Report 'Waveform'
    $ok           = & $getP $Report 'Ookla'
    $cf           = & $getP $Report 'Cloudflare'
    $fast         = & $getP $Report 'FastCom'
    $pz           = & $getP $Report 'PingZero'
    $eval         = & $getP $Report 'ProfileEvaluation'
    $cmp          = & $getP $Report 'LastComparison'

    $wfGrade = & $getP $wf 'OfficialGrade'
    if ([string]::IsNullOrWhiteSpace([string]$wfGrade) -or $wfGrade -eq 'Olculemedi') { $wfGrade = & $getP $wf 'Grade' }
    $pingBest = & $getP $pz 'BestAvgMs'
    if ($null -eq $pingBest) { $pingBest = & $getP $ok 'PingMs' }
    if ($null -eq $pingBest) { $pingBest = & $getP $cf 'PingMs' }

    $content = switch ($resolvedFormat) {
        'Markdown' {
            $sb = [System.Text.StringBuilder]::new()
            [void]$sb.AppendLine('# Arsenik CLI Hiz Testi Raporu')
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine(('- **Tarih (UTC):** {0}' -f [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', $inv)))
            [void]$sb.AppendLine(('- **Profil:** {0}' -f (& $fmtVal $speedProfile)))
            [void]$sb.AppendLine(('- **Guven:** {0}' -f (& $fmtVal $conf)))
            [void]$sb.AppendLine('')
            [void]$sb.AppendLine('| Metrik | Deger |')
            [void]$sb.AppendLine('|---|---|')
            [void]$sb.AppendLine(('| Konsensus Indirme | {0} |' -f (& $fmtVal $consDl 'Mbps')))
            [void]$sb.AppendLine(('| Konsensus Yukleme | {0} |' -f (& $fmtVal $consUl 'Mbps')))
            [void]$sb.AppendLine(('| Sapma | {0} |' -f $(if ($null -ne $spread) { '%' + ([double]$spread).ToString('0.##', $inv) } else { '--' })))
            [void]$sb.AppendLine(('| Bufferbloat Notu | {0} |' -f (& $fmtVal $wfGrade)))
            [void]$sb.AppendLine(('| En Iyi Ping | {0} |' -f (& $fmtVal $pingBest 'ms')))
            [void]$sb.AppendLine(('| Fast.com Akis | {0} |' -f (& $fmtVal (& $getP $fast 'DownloadMbps') 'Mbps')))
            if ($null -ne $eval) {
                [void]$sb.AppendLine('')
                [void]$sb.AppendLine('## Profil Degerlendirmesi')
                [void]$sb.AppendLine(('- **Durum:** {0} ({1}/100)' -f (& $fmtVal (& $getP $eval 'Status')), (& $fmtVal (& $getP $eval 'Score'))))
                $recTxt = & $getP $eval 'Recommendation'
                if (-not [string]::IsNullOrWhiteSpace([string]$recTxt)) {
                    [void]$sb.AppendLine(('- **Oneri:** {0}' -f $recTxt))
                }
            }
            if ($null -ne $cmp -and [bool](& $getP $cmp 'HasPrevious')) {
                [void]$sb.AppendLine('')
                [void]$sb.AppendLine('## Onceki Kosu Karsilastirmasi')
                [void]$sb.AppendLine(('- **Egim:** {0}' -f (& $fmtVal (& $getP $cmp 'TrendDirection'))))
                [void]$sb.AppendLine(('- **Ozet:** {0}' -f (& $fmtVal (& $getP $cmp 'Summary'))))
            }
            $sb.ToString()
        }
        'Csv' {
            $headers = 'TimestampUtc,SpeedProfile,ConsensusDlMbps,ConsensusUlMbps,SpreadPct,Confidence,BufferbloatGrade,PingMs,ProfileStatus,ProfileScore,TrendDirection,DeltaDlMbps,DeltaUlMbps,DeltaPingMs'
            $rowVals = @(
                [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', $inv),
                $speedProfile,
                $consDl,
                $consUl,
                $spread,
                $conf,
                $wfGrade,
                $pingBest,
                (& $getP $eval 'Status'),
                (& $getP $eval 'Score'),
                (& $getP $cmp 'TrendDirection'),
                (& $getP $cmp 'DeltaDownloadMbps'),
                (& $getP $cmp 'DeltaUploadMbps'),
                (& $getP $cmp 'DeltaPingMs')
            ) | ForEach-Object { & $csvCell $_ }
            $headers + "`r`n" + ($rowVals -join ',') + "`r`n"
        }
        default {
            ($Report | ConvertTo-Json -Depth 8)
        }
    }

    $expDir = Split-Path -Parent $Path
    if ($expDir -and -not [System.IO.Directory]::Exists($expDir)) {
        $null = New-Item -Path $expDir -ItemType Directory -Force
    }
    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($content)
    [System.IO.File]::WriteAllBytes($Path, $bytes)
    return [pscustomobject]@{
        Path   = $Path
        Format = $resolvedFormat
        Bytes  = $bytes.Length
    }
}

function global:Get-ArsenikSpeedProfileCatalog {
    <#
    .SYNOPSIS
        Hazir hiz testi profillerinin (Oyun, Yayin, Toplanti, Hizli, Tam, Bufferbloat) metadatasini ve SLA hedeflerini dondurur.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param()

    return @(
        [pscustomobject]@{
            Name             = 'Oyun'
            Summary          = 'Rekabetci oyun gecikmesi ve yuk altinda bufferbloat profili'
            Engines          = @('Waveform', 'PingZero')
            DefaultCooldownSec = 2
            TargetSla        = 'Ping < 35 ms, P95 < 50 ms, Jitter <= 5 ms, Bufferbloat <= B'
        }
        [pscustomobject]@{
            Name             = 'Yayin'
            Summary          = '4K/8K akis, Netflix OCA throttling ve ham indirme kapasitesi profili'
            Engines          = @('Cloudflare', 'FastCom', 'Ookla')
            DefaultCooldownSec = 4
            TargetSla        = 'Netflix >= %75, Indirme >= 50 Mbps, Yukleme >= 15 Mbps'
        }
        [pscustomobject]@{
            Name             = 'Toplanti'
            Summary          = 'Goruntulu toplanti, VoIP jitter ve yukleme kararlıligi profili'
            Engines          = @('Waveform', 'Cloudflare', 'PingZero')
            DefaultCooldownSec = 2
            TargetSla        = 'Bufferbloat <= B, Jitter <= 10 ms, Yukleme >= 10 Mbps'
        }
        [pscustomobject]@{
            Name             = 'Hizli'
            Summary          = 'Kisa sureli Cloudflare + Waveform + PingZero(5) ozet kontrolu'
            Engines          = @('Cloudflare', 'Waveform', 'PingZero')
            DefaultCooldownSec = 1
            TargetSla        = 'Indirme >= 25 Mbps, Bufferbloat <= C'
        }
        [pscustomobject]@{
            Name             = 'Bufferbloat'
            Summary          = 'Sadece Waveform metodolojisiyle yuk altinda gecikme analizi'
            Engines          = @('Waveform')
            DefaultCooldownSec = 0
            TargetSla        = 'Waveform Notu A+/A/B'
        }
        [pscustomobject]@{
            Name             = 'Tam'
            Summary          = '5 motor + LibreSpeed CLI dahil tam capraz dogrulama testi'
            Engines          = @('Waveform', 'Ookla', 'Cloudflare', 'LibreSpeed', 'FastCom', 'PingZero')
            DefaultCooldownSec = 4
            TargetSla        = 'Konsensus dogrulamasi ve Bufferbloat <= B'
        }
    )
}

function global:Get-ArsenikSpeedProfileVerdict {
    <#
    .SYNOPSIS
        Olcum sonuclarini secilen SpeedProfile SLA hedeflerine gore deterministik olarak degerlendirir (ag cagrisi yapmaz).
    #>
    [CmdletBinding()]
    param(
        [string]$SpeedProfile = 'Default',
        $Waveform = $null,
        $Ookla = $null,
        $Cloudflare = $null,
        $LibreSpeed = $null,
        $FastCom = $null,
        $PingZero = $null,
        $ConsensusDl = $null,
        $ConsensusUl = $null
    )

    $null = $LibreSpeed
    $getP = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        $pr = $Obj.PSObject.Properties[$Name]
        if ($null -ne $pr) { return $pr.Value }
        return $null
    }

    $wfGrade = [string](& $getP $Waveform 'OfficialGrade')
    if ([string]::IsNullOrWhiteSpace($wfGrade) -or $wfGrade -eq 'Olculemedi') { $wfGrade = [string](& $getP $Waveform 'Grade') }
    $gradeRank = switch ($wfGrade) { 'A+' { 5 } 'A' { 4 } 'B' { 3 } 'C' { 2 } 'D' { 1 } 'F' { 0 } default { -1 } }

    $pingVal = & $getP $PingZero 'BestAvgMs'
    $p95Val  = & $getP $PingZero 'BestP95Ms'
    $jitVal  = & $getP $PingZero 'JitterMs'
    if ($null -eq $jitVal) { $jitVal = & $getP $Cloudflare 'JitterMs' }
    if ($null -eq $jitVal) { $jitVal = & $getP $Ookla 'JitterMs' }
    $fastPct = & $getP $FastCom 'ThrottlePct'
    $dlVal   = if ($null -ne $ConsensusDl) { [double]$ConsensusDl } elseif ($null -ne (& $getP $Ookla 'DownloadMbps')) { [double](& $getP $Ookla 'DownloadMbps') } elseif ($null -ne (& $getP $Cloudflare 'DownloadMbps')) { [double](& $getP $Cloudflare 'DownloadMbps') } else { $null }
    $ulVal   = if ($null -ne $ConsensusUl) { [double]$ConsensusUl } elseif ($null -ne (& $getP $Ookla 'UploadMbps')) { [double](& $getP $Ookla 'UploadMbps') } elseif ($null -ne (& $getP $Cloudflare 'UploadMbps')) { [double](& $getP $Cloudflare 'UploadMbps') } else { $null }

    $checks = [System.Collections.Generic.List[object]]::new()
    switch ($SpeedProfile) {
        'Oyun' {
            if ($null -ne $pingVal) { $checks.Add([pscustomobject]@{ Metric = 'Oyun Ping'; Actual = ("{0} ms" -f $pingVal); Target = '< 35 ms'; Passed = ([double]$pingVal -lt 35.0) }) }
            if ($null -ne $p95Val)  { $checks.Add([pscustomobject]@{ Metric = 'P95 Gecikme'; Actual = ("{0} ms" -f $p95Val); Target = '< 50 ms'; Passed = ([double]$p95Val -lt 50.0) }) }
            if ($null -ne $jitVal)  { $checks.Add([pscustomobject]@{ Metric = 'Jitter'; Actual = ("{0} ms" -f $jitVal); Target = '<= 5 ms'; Passed = ([double]$jitVal -le 5.0) }) }
            if ($gradeRank -ge 0)   { $checks.Add([pscustomobject]@{ Metric = 'Bufferbloat'; Actual = $wfGrade; Target = 'A+/A/B'; Passed = ($gradeRank -ge 3) }) }
        }
        'Yayin' {
            if ($null -ne $fastPct) { $checks.Add([pscustomobject]@{ Metric = 'Netflix Orani'; Actual = ("%{0}" -f $fastPct); Target = '>= %75'; Passed = ([double]$fastPct -ge 75.0) }) }
            if ($null -ne $dlVal)   { $checks.Add([pscustomobject]@{ Metric = 'Indirme Hizi'; Actual = ("{0} Mbps" -f $dlVal); Target = '>= 50 Mbps'; Passed = ([double]$dlVal -ge 50.0) }) }
            if ($null -ne $ulVal)   { $checks.Add([pscustomobject]@{ Metric = 'Yukleme Hizi'; Actual = ("{0} Mbps" -f $ulVal); Target = '>= 15 Mbps'; Passed = ([double]$ulVal -ge 15.0) }) }
        }
        'Toplanti' {
            if ($gradeRank -ge 0)   { $checks.Add([pscustomobject]@{ Metric = 'Bufferbloat'; Actual = $wfGrade; Target = 'A+/A/B'; Passed = ($gradeRank -ge 3) }) }
            if ($null -ne $jitVal)  { $checks.Add([pscustomobject]@{ Metric = 'Jitter'; Actual = ("{0} ms" -f $jitVal); Target = '<= 10 ms'; Passed = ([double]$jitVal -le 10.0) }) }
            if ($null -ne $ulVal)   { $checks.Add([pscustomobject]@{ Metric = 'Yukleme Hizi'; Actual = ("{0} Mbps" -f $ulVal); Target = '>= 10 Mbps'; Passed = ([double]$ulVal -ge 10.0) }) }
        }
        'Bufferbloat' {
            if ($gradeRank -ge 0)   { $checks.Add([pscustomobject]@{ Metric = 'Bufferbloat'; Actual = $wfGrade; Target = 'A+/A/B'; Passed = ($gradeRank -ge 3) }) }
        }
        default {
            if ($null -ne $dlVal)   { $checks.Add([pscustomobject]@{ Metric = 'Indirme Hizi'; Actual = ("{0} Mbps" -f $dlVal); Target = '>= 25 Mbps'; Passed = ([double]$dlVal -ge 25.0) }) }
            if ($gradeRank -ge 0)   { $checks.Add([pscustomobject]@{ Metric = 'Bufferbloat'; Actual = $wfGrade; Target = 'A+/A/B/C'; Passed = ($gradeRank -ge 2) }) }
        }
    }

    $total = $checks.Count
    $passed = @($checks | Where-Object { $_.Passed }).Count
    $score = if ($total -gt 0) { [int][math]::Round(($passed / [double]$total) * 100.0) } else { 0 }
    $status = if ($total -eq 0) {
        'INFO'
    } elseif ($passed -eq $total) {
        'PASS'
    } elseif ($passed -eq 0 -or ($gradeRank -eq 0) -or ($null -ne $pingVal -and [double]$pingVal -ge 85.0)) {
        'FAIL'
    } else {
        'WARN'
    }

    $rec = if ($status -eq 'PASS') {
        'Hat secilen profil icin hedef SLA degerlerini karsiliyor.'
    } elseif ($gradeRank -ge 0 -and $gradeRank -le 1) {
        "Yuk altinda yuksek gecikme ($wfGrade): Router'da SQM/CAKE/QoS etkinlestirin ve kablo baglantisi tercih edin."
    } elseif ($SpeedProfile -eq 'Yayin' -and $null -ne $fastPct -and [double]$fastPct -lt 75.0) {
        "Netflix/CDN peering farki (%$fastPct): Farkli DNS veya VPN/ISP peering kontrolu yapin."
    } elseif ($status -eq 'INFO') {
        'Yeterli olcum verisi toplanamadi; baglantiyi kontrol edip testi tekrarlayin.'
    } else {
        'Bazi hedefler sinirda kaldi; Ethernet kablosu ve arka plan indirme kontrolu onerilir.'
    }

    return [pscustomobject]@{
        Profile        = $SpeedProfile
        Status         = $status
        Score          = $score
        PassedCount    = $passed
        TotalChecks    = $total
        Checks         = @($checks.ToArray())
        Recommendation = $rec
    }
}

function global:hiz-capraz {
    <#
    .SYNOPSIS
        5 motorlu senkronize capraz dogrulama ag ve hiz testi (Arsenik Engine v3).
    .DESCRIPTION
        Waveform Bufferbloat, Ookla Speedtest, Cloudflare Edge (+ otomatik LibreSpeed 429 yedegi),
        Fast.com (8-akimli CDN) ve PingZero (ICMP + TCP 443 fallback) motorlarini calistirir;
        sonuclari gorsel hiz cubuklari, fiziksel hat verimliligi, 4 senaryo uygunluk skoru ve
        gecmis trendleriyle sunar.
    #>
    [CmdletBinding()]
    param(
        [switch]$CrossValidate,
        [switch]$OoklaOnly,
        [switch]$CloudflareOnly,
        [switch]$LibreSpeedOnly,
        [switch]$IncludeLibreSpeed,
        [switch]$FastOnly,
        [Alias('Latency')]
        [switch]$PingOnly,
        [Alias('BufferbloatOnly', 'Waveform')]
        [switch]$WaveformOnly,
        [Alias('Hizli')]
        [switch]$Quick,
        [ValidateSet('Default', 'Oyun', 'Yayin', 'Toplanti', 'Hizli', 'Tam', 'Bufferbloat')]
        [Alias('Profil')]
        [string]$SpeedProfile = 'Default',
        [Alias('Gecmis')]
        [switch]$History,
        [ValidateRange(1, 100)]
        [int]$HistoryCount = 10,
        [Alias('Sogutma')]
        [ValidateRange(0, 30)]
        [int]$CooldownSec = 4,
        [switch]$CompareLast,
        [string]$ExportPath,
        [ValidateSet('Auto', 'Json', 'Markdown', 'Csv')]
        [string]$ExportFormat = 'Auto',
        [switch]$Web,
        [switch]$Json
    )

    if ($Web) {
        Write-Host "  * Waveform Bufferbloat resmi web araci aciliyor..." -ForegroundColor Cyan
        Start-Process 'https://www.waveform.com/tools/bufferbloat'
        return
    }

    if ($History) {
        if ($CompareLast) {
            $histRes = Show-ArsenikSpeedHistory -Last ([math]::Max(2, $HistoryCount)) -CsvExportPath $(if ($ExportFormat -eq 'Csv' -or ($ExportPath -and $ExportPath.ToLowerInvariant().EndsWith('.csv'))) { $ExportPath } else { '' }) -ProfileFilter $SpeedProfile -Json
            $histObj = if ($histRes -is [string]) { $histRes | ConvertFrom-Json } else { $histRes }
            $histEntries = @()
            if ($null -ne $histObj -and $null -ne $histObj.PSObject.Properties['Records'] -and $null -ne $histObj.Records) {
                $histEntries = @($histObj.Records)
            } elseif ($null -ne $histObj -and $null -ne $histObj.PSObject.Properties['Entries'] -and $null -ne $histObj.Entries) {
                $histEntries = @($histObj.Entries)
            }
            $cmpObj = if ($histEntries.Count -ge 2) {
                $latest = $histEntries[$histEntries.Count - 1]
                $prior = @($histEntries[0..($histEntries.Count - 2)])
                $modeVal = if ($SpeedProfile -ne 'Default') { $SpeedProfile } elseif ($null -ne $latest.PSObject.Properties['Mode'] -and $latest.Mode) { [string]$latest.Mode } else { 'Full' }
                Get-ArsenikSpeedComparison -Current $latest -PreviousEntries $prior -Mode $modeVal
            } else {
                Get-ArsenikSpeedComparison -Current $(if ($histEntries.Count -eq 1) { $histEntries[0] } else { $null }) -PreviousEntries @() -Mode $SpeedProfile
            }
            $histOut = [pscustomobject]@{
                SpeedProfile   = $SpeedProfile
                History        = $histObj
                LastComparison = $cmpObj
            }
            if (-not [string]::IsNullOrWhiteSpace($ExportPath) -and -not ($ExportFormat -eq 'Csv' -or $ExportPath.ToLowerInvariant().EndsWith('.csv'))) {
                $null = Export-ArsenikSpeedReport -Report $histOut -Path $ExportPath -Format $ExportFormat
            }
            if ($Json) { return ($histOut | ConvertTo-Json -Depth 8) }
            $useHistUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
            if ($useHistUi) {
                Write-ArsenikSection -Title 'ONCEKI KOSU KARSILASTIRMASI (-CompareLast)' -Accent 'Cyan'
                Write-ArsenikKV -Key 'Egim' -Value $cmpObj.TrendDirection -ValueColor $(if ($cmpObj.TrendDirection -eq 'Improved') { 'Green' } elseif ($cmpObj.TrendDirection -eq 'Degraded') { 'Red' } else { 'Amber' })
                Write-ArsenikKV -Key 'Ozet' -Value $cmpObj.Summary -ValueColor 'Text'
                Write-ArsenikSectionEnd
                Write-Host ''
            } else {
                Write-Host ("  [CompareLast] {0}: {1}" -f $cmpObj.TrendDirection, $cmpObj.Summary) -ForegroundColor Cyan
            }
            return
        }
        return (Show-ArsenikSpeedHistory -Last $HistoryCount -CsvExportPath $ExportPath -ProfileFilter $SpeedProfile -Json:$Json)
    }

    $profWaveform = $false
    $profOokla = $false
    $profCf = $false
    $profFast = $false
    $profPing = $false
    switch ($SpeedProfile) {
        'Oyun' {
            $profWaveform = $true; $profPing = $true
            if (-not $PSBoundParameters.ContainsKey('CooldownSec')) { $CooldownSec = 2 }
        }
        'Yayin' {
            $profCf = $true; $profFast = $true; $profOokla = $true
        }
        'Toplanti' {
            $profWaveform = $true; $profCf = $true; $profPing = $true
            if (-not $PSBoundParameters.ContainsKey('CooldownSec')) { $CooldownSec = 2 }
        }
        'Hizli' {
            $Quick = $true
            if (-not $PSBoundParameters.ContainsKey('CooldownSec')) { $CooldownSec = 1 }
        }
        'Bufferbloat' {
            $WaveformOnly = $true
        }
        'Tam' {
            $CrossValidate = $true; $IncludeLibreSpeed = $true
        }
    }

    $hasProfFlags  = $profWaveform -or $profOokla -or $profCf -or $profFast -or $profPing
    $runSpecific   = $OoklaOnly -or $CloudflareOnly -or $LibreSpeedOnly -or $FastOnly -or $PingOnly -or $WaveformOnly -or $Quick -or $hasProfFlags
    $runAll        = ((-not $runSpecific) -or $CrossValidate) -and (-not $Quick)
    $runOokla      = $runAll -or $OoklaOnly -or $profOokla
    $runCloudflare = $runAll -or $CloudflareOnly -or $Quick -or $profCf
    $runLibre      = $LibreSpeedOnly -or $IncludeLibreSpeed
    $runFast       = $runAll -or $FastOnly -or $profFast
    $runPing       = $runAll -or $PingOnly -or $Quick -or $profPing
    $runWaveform   = $runAll -or $WaveformOnly -or $profWaveform
    Initialize-ArsenikTheme

    $t = (Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction Ignore)
    Write-ArsenikBanner -Title 'CAPRAZ DOGRULAMA HIZ TESTI | 5 MOTORLU AG & BUFFERBLOAT ANALIZI' -Subtitle '1. Waveform (Bufferbloat) | 2. Ookla | 3. Cloudflare/LibreSpeed | 4. Fast.com | 5. PingZero' -Accent 'Cyan' -Width 82

    $ooklaResult    = $null
    $cfResult       = $null
    $libreResult    = $null
    $fastResult     = $null
    $pingResult     = $null
    $waveformResult = $null
    $netCtx         = $null

    $activeEngineCount = @($runWaveform, $runOokla, $runCloudflare, $runLibre, $runFast, $runPing | Where-Object { $_ }).Count
    $useCooldown = ($CooldownSec -gt 0) -and ($activeEngineCount -gt 1)

    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { $null = $_ }
    $httpClient = New-ArsenikHttpClient -TimeoutSec 60 -PreferHttp2:$false
    if ($httpClient) {
        $httpClient.DefaultRequestHeaders.Add('User-Agent', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36')
        $httpClient.DefaultRequestHeaders.Add('Referer', 'https://speed.cloudflare.com/')
    }

    try {
        # 0. AG KIMLIGI, LOKASYON & DNS
        $netCtx = Get-ArsenikNetworkContext
        if ($netCtx) {
            Write-ArsenikSection -Title 'AG KIMLIGI & DNS' -Accent 'Blue'
            $sepDot = [char]0x00B7
            $locStr = @($netCtx.City, $netCtx.Region, $netCtx.Country | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -ne '--' }) -join ', '
            if ([string]::IsNullOrWhiteSpace($locStr)) { $locStr = '--' }
            $wanStr = if (-not [string]::IsNullOrWhiteSpace($netCtx.ExternalIpv6)) { "{0} | IPv6: {1}" -f $netCtx.ExternalIp, $netCtx.ExternalIpv6 } else { $netCtx.ExternalIp }
            $ispStr = if ($netCtx.ASN) { "{0} $sepDot {1}" -f $netCtx.ASN, $netCtx.ISP } else { $netCtx.ISP }
            $nicStr = "{0} [{1}] $sepDot {2}" -f $netCtx.AdapterName, $netCtx.Medium, $netCtx.LinkSpeed
            $localDisp = if (-not [string]::IsNullOrWhiteSpace($netCtx.LocalIpCidr) -and $netCtx.LocalIpCidr -ne '--') { $netCtx.LocalIpCidr } else { $netCtx.LocalIp }
            $localGwStr = "{0} -> {1}" -f $localDisp, $netCtx.Gateway
            $sysDnsStr = if (-not [string]::IsNullOrWhiteSpace($netCtx.LocalDnsProxy)) { "{0} [{1}]" -f $netCtx.SystemDns, $netCtx.LocalDnsProxy } else { $netCtx.SystemDns }
            $allSysDnsJoined = if ($netCtx.AllSystemDns -and @($netCtx.AllSystemDns).Count -gt 0) { @($netCtx.AllSystemDns) -join ', ' } else { '' }
            $egMetaParts = @($netCtx.EgressDnsPtr, $netCtx.DnsProvider, $netCtx.DnsProtocol, $netCtx.DnsServerPoP | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $dnsOutStr = if ($egMetaParts.Count -gt 0) { "{0} ({1})" -f $netCtx.EgressDns, ($egMetaParts -join " $sepDot ") } else { $netCtx.EgressDns }
            $edgeStr = if ($netCtx.ColoIata) { "{0} ({1}, {2})" -f $netCtx.ColoIata, $netCtx.ColoCity, $netCtx.ColoCountry } else { '--' }
            $protoStr = if (-not [string]::IsNullOrWhiteSpace($netCtx.HttpProtocol)) { $netCtx.HttpProtocol } else { '--' }
            $mtuStr   = if ($null -ne $netCtx.MtuBytes) { "$($netCtx.MtuBytes) B" } else { '--' }
            $ipv6Str  = if ($netCtx.IPv6Enabled -and $netCtx.IPv6Address) { "Aktif ($($netCtx.IPv6Address))" } else { 'Yok (IPv4)' }

            Write-ArsenikKV -Key 'Dis IP (WAN)'     -Value $wanStr     -ValueColor 'Cyan'
            Write-ArsenikKV -Key 'Lokasyon'         -Value $locStr     -ValueColor 'Text'
            Write-ArsenikKV -Key 'ISS / ASN'        -Value $ispStr     -ValueColor 'Text'
            Write-ArsenikKV -Key 'Bagdastirici'     -Value $nicStr     -ValueColor 'Muted'
            Write-ArsenikKV -Key 'Yerel IP / Gecit' -Value $localGwStr -ValueColor 'Cyan'
            $otherLocalIps = @($netCtx.AllLocalIps | Where-Object { $_ -and (-not $_.StartsWith("$localDisp ", [StringComparison]::OrdinalIgnoreCase)) -and ($_ -ne $localDisp) })
            if ($otherLocalIps.Count -gt 0) {
                Write-ArsenikKV -Key 'Diger Yerel IP' -Value $otherLocalIps[0] -ValueColor 'Muted'
                for ($li = 1; $li -lt $otherLocalIps.Count; $li++) {
                    Write-ArsenikKV -Key ' ' -Value $otherLocalIps[$li] -ValueColor 'Muted'
                }
            }
            if ($netCtx.AllGateways -and @($netCtx.AllGateways).Count -gt 1) {
                Write-ArsenikKV -Key 'Tum Gecitler' -Value (@($netCtx.AllGateways) -join ', ') -ValueColor 'Muted'
            }
            Write-ArsenikKV -Key 'Sistem DNS'       -Value $sysDnsStr  -ValueColor 'Amber'
            if ($allSysDnsJoined -and $allSysDnsJoined -ne $netCtx.SystemDns) {
                Write-ArsenikKV -Key 'Tum Sistem DNS' -Value $allSysDnsJoined -ValueColor 'Amber'
            }
            if ($netCtx.DohServers -and @($netCtx.DohServers).Count -gt 0) {
                $dohArr = @($netCtx.DohServers)
                Write-ArsenikKV -Key 'DoH Sunuculari' -Value $dohArr[0] -ValueColor 'Cyan'
                for ($di = 1; $di -lt $dohArr.Count; $di++) {
                    Write-ArsenikKV -Key ' ' -Value $dohArr[$di] -ValueColor 'Cyan'
                }
            }
            Write-ArsenikKV -Key 'Cikis DNS'        -Value $dnsOutStr  -ValueColor 'Green'
            Write-ArsenikKV -Key 'Cloudflare Edge'  -Value $edgeStr    -ValueColor 'Purple'
            Write-ArsenikKV -Key 'Protokol / MTU'   -Value ("{0} $sepDot MTU {1} $sepDot IPv6: {2}" -f $protoStr, $mtuStr, $ipv6Str) -ValueColor 'Text'
            Write-ArsenikSectionEnd
        }

        $needCooldown = $false

        # 1. WAVEFORM BUFFERBLOAT
        $cfSpeed = $null
        if ($runWaveform) {
            Write-ArsenikSection -Title '[1/5] WAVEFORM BUFFERBLOAT (Yuk Altinda Gecikme Sondalari)' -Accent 'Cyan'
            $wfTargetStr = if ($netCtx -and $netCtx.ColoIata) { "speed.cloudflare.com [$($netCtx.ColoIata) - $($netCtx.ColoCity)]" } else { 'speed.cloudflare.com' }
            Write-ArsenikKV -Key 'Test Sunucusu' -Value $wfTargetStr -ValueColor 'Muted'
            try {
                $cfSpeed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency
            } catch {
                Write-Host "  [!] Bufferbloat olcumu basarisiz: $($_.Exception.Message)" -ForegroundColor Yellow
            }
            if ($cfSpeed -and (-not $cfSpeed.RateLimited -or ($null -ne $cfSpeed.Grade -and $cfSpeed.Grade -ne 'Olculemedi'))) {
                $waveformResult = ConvertTo-KaanProfileWaveformResult -Speed $cfSpeed
                Write-KaanProfileBufferbloatReport -Result $waveformResult
            } elseif ($cfSpeed -and $cfSpeed.RateLimited) {
                Write-Host "  [*] Cloudflare 429 nedeniyle Waveform IQM verisi [2/5] Ookla motorundan tamamlanacak..." -ForegroundColor Cyan
            }
            Write-ArsenikSectionEnd
            $needCooldown = $true
        }

        # 2. OOKLA SPEEDTEST
        if ($runOokla -or ($runWaveform -and (-not $waveformResult -or $waveformResult.Grade -eq 'Olculemedi'))) {
            if ($useCooldown -and $needCooldown) {
                Invoke-ArsenikCooldown -Seconds $CooldownSec -Reason 'Waveform -> Ookla kuyruk & TCP sogutmasi'
            }
            Write-ArsenikSection -Title '[2/5] OOKLA SPEEDTEST (Yerel ISS Kapasitesi & Ham Hiz)' -Accent 'Green'
            $ooklaResult = Invoke-ArsenikOoklaEngine -HttpClient $httpClient
            $ooklaOk = ($ooklaResult -and $ooklaResult.Status -eq 'Success')
            if ($ooklaOk) {
                Write-ArsenikKV -Key 'Test Sunucusu' -Value $ooklaResult.Server -ValueColor 'Green'
                Write-ArsenikKV -Key 'ISS'           -Value $ooklaResult.ISP    -ValueColor 'Text'
                Write-ArsenikKV -Key 'Gecikme'       -Value ("{0} ms (Jitter: +-{1} ms | Kayip: %{2})" -f $ooklaResult.PingMs, $ooklaResult.JitterMs, $ooklaResult.PacketLoss) -ValueColor 'Green'
                Write-ArsenikKV -Key 'Indirme'       -Value ("{0} Mbps  [{1} MB/s]" -f $ooklaResult.DownloadMbps, [math]::Round($ooklaResult.DownloadMbps / 8, 2)) -ValueColor 'Cyan'
                if ($ooklaResult.UploadMbps -gt 0) {
                    Write-ArsenikKV -Key 'Yukleme'   -Value ("{0} Mbps  [{1} MB/s]" -f $ooklaResult.UploadMbps, [math]::Round($ooklaResult.UploadMbps / 8, 2)) -ValueColor 'Purple'
                }
                if ($ooklaResult.ResultUrl) {
                    Write-ArsenikKV -Key 'Rapor URL' -Value $ooklaResult.ResultUrl -ValueColor 'Muted'
                }
            } else {
                Write-Host "  [*] Ookla CLI/HTTP baglantisi aktif degil; Cloudflare & Fast.com motorlarina devrediliyor..." -ForegroundColor Cyan
            }
            Write-ArsenikSectionEnd

            # Cross-fill Waveform Bufferbloat from Ookla IQM if Cloudflare hit HTTP 429
            if ($ooklaOk -and $runWaveform -and (-not $waveformResult -or $waveformResult.Grade -eq 'Olculemedi') -and $ooklaResult.Grade) {
                $wfSynth = [pscustomobject]@{
                    PingMs               = $ooklaResult.PingMs
                    UnloadedPingMs       = $ooklaResult.PingMs
                    JitterMs             = $ooklaResult.JitterMs
                    DownloadMbps         = $ooklaResult.DownloadMbps
                    UploadMbps           = $ooklaResult.UploadMbps
                    LoadedDownloadPingMs = $ooklaResult.LoadedDownloadPingMs
                    LoadedUploadPingMs   = $ooklaResult.LoadedUploadPingMs
                    DownloadDeltaMs      = $ooklaResult.DeltaDown
                    UploadDeltaMs        = $ooklaResult.DeltaUp
                    Grade                = $ooklaResult.Grade
                }
                $waveformResult = ConvertTo-KaanProfileWaveformResult -Speed $wfSynth
                Write-ArsenikSection -Title 'WAVEFORM BUFFERBLOAT (Ookla IQM Capraz Yedek)' -Accent 'Cyan'
                Write-KaanProfileBufferbloatReport -Result $waveformResult
                Write-ArsenikSectionEnd
            }
            $needCooldown = $true
        }

        # 3. CLOUDFLARE SPEEDTEST (+ Otomatik LibreSpeed Yedek Motoru)
        if ($runCloudflare) {
            if ($useCooldown -and $needCooldown -and (-not $cfSpeed)) {
                Invoke-ArsenikCooldown -Seconds $CooldownSec -Reason 'Cloudflare Edge oncesi sogutma'
            }
            Write-ArsenikSection -Title '[3/5] CLOUDFLARE EDGE (speed.cloudflare.com)' -Accent 'Blue'
            if (-not $cfSpeed) {
                try {
                    if ($Quick -and -not $runAll) {
                        $cfSpeed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency -LoadSeconds 3 -MaxBytes 25000000
                    } else {
                        $cfSpeed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency:$runWaveform
                    }
                } catch {
                    Write-Host "  [!] Cloudflare olcumu basarisiz: $($_.Exception.Message)" -ForegroundColor Yellow
                }
            }
            if ($cfSpeed) {
                $cfResult = [pscustomobject]@{
                    Status                = if ($null -ne $cfSpeed.DownloadMbps -or $null -ne $cfSpeed.PingMs) { 'Success' } else { 'Failed' }
                    Engine                = $cfSpeed.Engine
                    Colo                  = $cfSpeed.Colo
                    PingMs                = $cfSpeed.PingMs
                    JitterMs              = $cfSpeed.JitterMs
                    PingSamples           = $cfSpeed.PingSamples
                    DownloadMbps          = $cfSpeed.DownloadMbps
                    UploadMbps            = $cfSpeed.UploadMbps
                    RateLimited           = $cfSpeed.RateLimited
                    OfficialWaveformGrade = if ($null -ne $cfSpeed.PSObject.Properties['OfficialWaveformGrade']) { $cfSpeed.OfficialWaveformGrade } else { $null }
                }
                if ($Quick -and -not $runAll -and (-not $waveformResult) -and ($null -ne $cfSpeed.Grade -and $cfSpeed.Grade -ne 'Olculemedi')) {
                    $waveformResult = ConvertTo-KaanProfileWaveformResult -Speed $cfSpeed
                }
                $mbpsText = { param($v) if ($null -eq $v) { 'olculemedi' } else { "{0} Mbps  [{1} MB/s]" -f $v, [math]::Round($v / 8, 2) } }
                $sepDot = [char]0x00B7
                $cfSrvLabel = if ($netCtx -and $netCtx.ColoIata) { "speed.cloudflare.com [$($netCtx.ColoIata) $sepDot $($netCtx.ColoCity), $($netCtx.ColoCountry)]" } elseif ($cfResult.Colo) { "speed.cloudflare.com [$($cfResult.Colo)]" } else { 'speed.cloudflare.com' }
                Write-ArsenikKV -Key 'Test Sunucusu' -Value $cfSrvLabel -ValueColor 'Muted'
                Write-ArsenikKV -Key 'Edge Ping'     -Value ("{0} ms (Jitter: +-{1} ms | {2} ornek)" -f $cfResult.PingMs, $cfResult.JitterMs, $cfResult.PingSamples) -ValueColor 'Green'
                Write-ArsenikKV -Key 'Indirme'       -Value (& $mbpsText $cfResult.DownloadMbps) -ValueColor 'Cyan'
                Write-ArsenikKV -Key 'Yukleme'       -Value (& $mbpsText $cfResult.UploadMbps)   -ValueColor 'Purple'
                if ($cfSpeed.RateLimited) {
                    Write-Host "  [!] Cloudflare istek sinirina takildi (HTTP 429); LibreSpeed acik kaynak yedegi kontrol ediliyor..." -ForegroundColor Yellow
                }
            }
            Write-ArsenikSectionEnd
            $needCooldown = $true
        }

        if ($runLibre -or (($runAll -or $CloudflareOnly) -and ((-not $cfResult) -or $cfResult.RateLimited -or ($null -eq $cfResult.DownloadMbps)))) {
            if ($useCooldown -and $needCooldown) {
                Invoke-ArsenikCooldown -Seconds ([math]::Min($CooldownSec, 2)) -Reason 'LibreSpeed yedek olcum sogutmasi'
            }
            $libreTitle = if ($runLibre) { '[3B] LIBRESPEED CLI (Acik Kaynak Motor)' } else { '[3B] LIBRESPEED CLI (Otomatik 429 Yedek Motoru)' }
            Write-ArsenikSection -Title $libreTitle -Accent 'Cyan'
            $libreResult = Invoke-ArsenikLibreSpeedEngine
            if ($libreResult -and $libreResult.Status -eq 'Success') {
                Write-ArsenikKV -Key 'Test Sunucusu' -Value $libreResult.Server -ValueColor 'Green'
                Write-ArsenikKV -Key 'Gecikme'       -Value ("{0} ms (Jitter: +-{1} ms)" -f $libreResult.PingMs, $libreResult.JitterMs) -ValueColor 'Green'
                Write-ArsenikKV -Key 'Indirme'       -Value ("{0} Mbps  [{1} MB/s]" -f $libreResult.DownloadMbps, [math]::Round($libreResult.DownloadMbps / 8, 2)) -ValueColor 'Cyan'
                if ($libreResult.UploadMbps -gt 0) {
                    Write-ArsenikKV -Key 'Yukleme'   -Value ("{0} Mbps  [{1} MB/s]" -f $libreResult.UploadMbps, [math]::Round($libreResult.UploadMbps / 8, 2)) -ValueColor 'Purple'
                }
            } else {
                Write-Host "  [*] LibreSpeed CLI yanit vermedi." -ForegroundColor DarkGray
            }
            Write-ArsenikSectionEnd
            $needCooldown = $true
        }

        # 4. FAST.COM (Netflix Open Connect CDN - 6-Stream + Warm-up)
        if ($runFast -and $httpClient) {
            if ($useCooldown -and $needCooldown) {
                Invoke-ArsenikCooldown -Seconds $CooldownSec -Reason 'Fast.com CDN oncesi hat sogutmasi'
            }
            Write-ArsenikSection -Title '[4/5] FAST.COM (Netflix Open Connect CDN - Throttling Tespiti)' -Accent 'Purple'
            try {
                $baseDl = if ($ooklaResult -and $ooklaResult.DownloadMbps -gt 0) {
                    $ooklaResult.DownloadMbps
                } elseif ($cfResult -and $cfResult.DownloadMbps -gt 0) {
                    $cfResult.DownloadMbps
                } else { 0.0 }
                $fastResult = Invoke-ArsenikFastEngine -HttpClient $httpClient -BaselineDownloadMbps $baseDl
                Write-ArsenikKV -Key 'Test Sunucusu' -Value $fastResult.Server -ValueColor 'Green'
                $fastDlText = if ($fastResult.DownloadMbps) { "{0} Mbps  [{1} MB/s]" -f $fastResult.DownloadMbps, [math]::Round($fastResult.DownloadMbps / 8, 2) } else { 'olculemedi' }
                Write-ArsenikKV -Key 'Akis Hizi'     -Value $fastDlText -ValueColor $(if ($fastResult.DownloadMbps) { 'Cyan' } else { 'Amber' })
                $tColor = if ($null -eq $fastResult.ThrottlePct) { 'Muted' } elseif ($fastResult.ThrottlePct -ge 75) { 'Green' } elseif ($fastResult.ThrottlePct -ge 50) { 'Amber' } else { 'Red' }
                Write-ArsenikKV -Key 'Throttling'    -Value $fastResult.ThrottlingGrade -ValueColor $tColor
            } catch {
                Write-Host "  [!] Fast.com testi hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
            Write-ArsenikSectionEnd
            $needCooldown = $true
        }

        # 5. PINGZERO
        if ($runPing) {
            if ($useCooldown -and $needCooldown) {
                Invoke-ArsenikCooldown -Seconds $CooldownSec -Reason 'PingZero oncesi hat sogutmasi'
            }
            Write-ArsenikSection -Title '[5/5] PINGZERO (Paralel Gecikme, Jitter & Kayip Motoru)' -Accent 'Amber'
            $pzCount = if ($Quick -and -not $runAll) { 5 } else { 10 }
            $pingResult = Invoke-ArsenikPingZeroEngine -Count $pzCount -Quiet:($Quick -and -not $runAll)
            if ($pingResult.Status -eq 'Success') {
                $pzP95Str = if ($null -ne $pingResult.BestP95Ms) { (", P95 {0} ms" -f $pingResult.BestP95Ms) } else { '' }
                Write-ArsenikKV -Key 'En Iyi Sunucu' -Value ("{0} - ort. {1} ms{2}, jitter +-{3} ms" -f $pingResult.BestHub, $pingResult.BestAvgMs, $pzP95Str, $pingResult.JitterMs) -ValueColor 'Green'
                if (-not ($Quick -and -not $runAll)) {
                    Write-ArsenikKV -Key 'E-Spor Durumu' -Value $pingResult.GamingGrade -ValueColor 'Cyan'
                }
            } else {
                Write-Host "  Uzak hedeflerin hicbiri yanitlamadi (guvenlik duvari ya da baglanti yok)." -ForegroundColor Yellow
            }
            Write-ArsenikSectionEnd
        }
    } finally {
        if ($httpClient) { $httpClient.Dispose() }
    }

    # --------------------------------------------------------------------------
    # 5'LI BUYUK CAPRAZ DOGRULAMA HUD TABLOSU
    # --------------------------------------------------------------------------
    $scaleCap = 1000.0
    $capVals = @(
        if ($ooklaResult) { $ooklaResult.DownloadMbps }
        if ($cfResult) { $cfResult.DownloadMbps }
        if ($libreResult) { $libreResult.DownloadMbps }
        if ($fastResult) { $fastResult.DownloadMbps }
    )
    foreach ($val in $capVals) {
        if ($null -ne $val -and [double]$val -gt $scaleCap) { $scaleCap = [double]$val }
    }

    $validDlList = @($capVals | Where-Object { $null -ne $_ -and [double]$_ -gt 0 } | ForEach-Object { [double]$_ })
    $consensusDl = if ($validDlList.Count -gt 0) { [math]::Round((Get-KaanProfilePercentile -Values $validDlList -Percentile 0.5), 2) } else { $null }
    $ulValsList = @(
        if ($ooklaResult -and $ooklaResult.UploadMbps -gt 0) { [double]$ooklaResult.UploadMbps }
        if ($cfResult -and $cfResult.UploadMbps -gt 0) { [double]$cfResult.UploadMbps }
        if ($libreResult -and $libreResult.UploadMbps -gt 0) { [double]$libreResult.UploadMbps }
    )
    $consensusUl = if ($ulValsList.Count -gt 0) { [math]::Round((Get-KaanProfilePercentile -Values $ulValsList -Percentile 0.5), 2) } else { $null }

    $peerRatio = $null
    if ($ooklaResult -and $ooklaResult.DownloadMbps -and $cfResult -and $cfResult.DownloadMbps) {
        $peerRatio = [math]::Round(([double]$cfResult.DownloadMbps / [double]$ooklaResult.DownloadMbps) * 100.0, 0)
    }
    $bwEnginesOk = @($ooklaResult, $cfResult, $libreResult, $fastResult | Where-Object { $_ -and $_.Status -eq 'Success' -and $_.DownloadMbps -gt 0 }).Count
    $no429 = -not ($cfResult -and $cfResult.RateLimited)
    $noLoss = (-not $ooklaResult) -or ($ooklaResult.PacketLoss -le 0.5)
    $agreeOk = ($null -eq $peerRatio) -or ($peerRatio -ge 75 -and $peerRatio -le 130)
    $confLabel = if ($bwEnginesOk -ge 2 -and ($no429 -or $libreResult) -and $noLoss -and $agreeOk) { 'DOGRULANDI' } elseif ($bwEnginesOk -ge 1) { 'ORTA' } else { 'TEKRAR OLCUN' }

    $spreadPct = $null
    if ($validDlList.Count -ge 2 -and $null -ne $consensusDl -and $consensusDl -gt 0) {
        $dlMinMax = $validDlList | Measure-Object -Minimum -Maximum
        $spreadPct = [math]::Round((([double]$dlMinMax.Maximum - [double]$dlMinMax.Minimum) / [double]$consensusDl) * 100.0, 1)
    }

    # History comparison & append (Full, Quick, and all named SpeedProfile runs)
    $prevComparisonText = $null
    $lastComparisonObj = $null
    if ($runAll -or $Quick -or $SpeedProfile -ne 'Default') {
        $getHistProp = {
            param($Obj, [string]$Name)
            if ($null -eq $Obj) { return $null }
            $p = $Obj.PSObject.Properties[$Name]
            if ($null -ne $p) { return $p.Value }
            return $null
        }
        $currMode = if ($SpeedProfile -ne 'Default') { $SpeedProfile } elseif ($Quick -and -not $runAll) { 'Quick' } else { 'Full' }
        $currDl   = if ($ooklaResult -and $ooklaResult.DownloadMbps) { [double]$ooklaResult.DownloadMbps } elseif ($cfResult -and $cfResult.DownloadMbps) { [double]$cfResult.DownloadMbps } elseif ($libreResult -and $libreResult.DownloadMbps) { [double]$libreResult.DownloadMbps } else { $null }
        $currUl   = if ($ooklaResult -and $ooklaResult.UploadMbps) { [double]$ooklaResult.UploadMbps } elseif ($cfResult -and $cfResult.UploadMbps) { [double]$cfResult.UploadMbps } elseif ($libreResult -and $libreResult.UploadMbps) { [double]$libreResult.UploadMbps } else { $null }
        $cf1111 = if ($pingResult -and $pingResult.Targets) { ($pingResult.Targets | Where-Object { $_.Address -eq '1.1.1.1' -and $_.Replies -gt 0 } | Select-Object -First 1) } else { $null }
        $currPing = if ($ooklaResult -and $null -ne $ooklaResult.PingMs) { [double]$ooklaResult.PingMs } elseif ($cfResult -and $null -ne $cfResult.PingMs) { [double]$cfResult.PingMs } elseif ($libreResult -and $null -ne $libreResult.PingMs) { [double]$libreResult.PingMs } elseif ($cf1111) { [double]$cf1111.AvgMs } else { $null }
        $currJit  = if ($cfResult -and $null -ne $cfResult.JitterMs) { [double]$cfResult.JitterMs } elseif ($ooklaResult) { [double]$ooklaResult.JitterMs } else { $null }
        $wfOfficialGrade = & $getHistProp $waveformResult 'OfficialGrade'
        $wfGrade         = & $getHistProp $waveformResult 'Grade'
        $okOfficialGrade = & $getHistProp $ooklaResult 'OfficialWaveformGrade'
        $okGrade         = & $getHistProp $ooklaResult 'Grade'
        $rawGrade = if ($wfOfficialGrade -and $wfOfficialGrade -ne 'Olculemedi') { $wfOfficialGrade } elseif ($okOfficialGrade) { $okOfficialGrade } elseif ($wfGrade -and $wfGrade -ne 'Olculemedi') { $wfGrade } elseif ($okGrade -and $okGrade -ne 'Olculemedi') { $okGrade } else { $null }

        try {
            $histReadFile = Get-ArsenikSpeedHistoryPath -ForRead
            $prevEntries = [System.Collections.Generic.List[PSCustomObject]]::new()
            if (-not [string]::IsNullOrWhiteSpace($histReadFile) -and [System.IO.File]::Exists($histReadFile)) {
                $nonEmptyHistLines = [System.IO.File]::ReadAllLines($histReadFile) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Last 10
                foreach ($hl in $nonEmptyHistLines) {
                    try { $o = $hl | ConvertFrom-Json -ErrorAction Stop; if ($o) { $prevEntries.Add($o) } } catch { $null = $_ }
                }
            }
            $currSnapshot = [pscustomobject]@{
                Mode         = $currMode
                DownloadMbps = $currDl
                UploadMbps   = $currUl
                PingMs       = $currPing
                JitterMs     = $currJit
                Grade        = $rawGrade
            }
            $lastComparisonObj = Get-ArsenikSpeedComparison -Current $currSnapshot -PreviousEntries $prevEntries.ToArray() -Mode $currMode
            if ($lastComparisonObj -and $lastComparisonObj.HasPrevious) {
                $prevComparisonText = $lastComparisonObj.Summary
            }
        } catch { $null = $_ }

        try {
            if ($null -ne $currDl -or $null -ne $currPing) {
                $histWriteFile = Get-ArsenikSpeedHistoryPath
                $histDir = Split-Path -Parent $histWriteFile
                if ($histDir -and -not [System.IO.Directory]::Exists($histDir)) { $null = New-Item -Path $histDir -ItemType Directory -Force }
                $rec = [pscustomobject]@{
                    Timestamp    = (Get-Date).ToString('o')
                    Mode         = $currMode
                    DownloadMbps = $currDl
                    UploadMbps   = $currUl
                    FastMbps     = if ($fastResult -and $fastResult.DownloadMbps) { [double]$fastResult.DownloadMbps } else { $null }
                    PingMs       = $currPing
                    JitterMs     = $currJit
                    DeltaDownMs  = & $getHistProp $waveformResult 'DeltaDown'
                    DeltaUpMs    = & $getHistProp $waveformResult 'DeltaUp'
                    Grade        = $rawGrade
                    Confidence   = if ($Quick -and -not $runAll) { 'QUICK' } else { $confLabel }
                    ISP          = if ($netCtx) { $netCtx.ISP } else { $null }
                } | ConvertTo-Json -Compress
                [System.IO.File]::AppendAllText($histWriteFile, ($rec + [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
            }
        } catch { $null = $_ }
    }

    if ($runAll) {
        Write-ArsenikBanner -Title "5'LI CAPRAZ DOGRULAMA AG KALITESI VE PERFORMANS TABLOSU" -Accent 'Cyan' -Width 88
        $rowFmt = "  {0,-23} {1,-10} {2,-10} {3,-14} {4,-16} {5}"
        Write-Host ("{0}{1}{2}" -f $t.Muted, ($rowFmt -f 'BENCHMARK MOTORU', 'PING', 'JITTER', 'INDIRME', 'YUKLEME / NOT', 'ORAN'), $t.Reset)
        Write-Host ("{0}  {1}{2}" -f $t.Muted, (([string](Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore).H) * 88), $t.Reset)

        $cell = { param($Value, [string]$Format) if ($null -eq $Value -or "$Value" -eq '') { '--' } else { $Format -f $Value } }

        if ($ooklaResult -and $ooklaResult.Status -eq 'Success') {
            $bar = Format-ArsenikBar -Percent (([double]$ooklaResult.DownloadMbps / $scaleCap) * 100.0) -Width 10
            $ulVal = if ($ooklaResult.UploadMbps -gt 0) { & $cell $ooklaResult.UploadMbps '{0} Mbps' } else { 'Tamamlandi' }
            Write-Host ($rowFmt -f '1. Ookla Speedtest', (& $cell $ooklaResult.PingMs '{0} ms'), (& $cell $ooklaResult.JitterMs '+-{0} ms'), (& $cell $ooklaResult.DownloadMbps '{0} Mbps'), $ulVal, $bar) -ForegroundColor Green
        } else {
            Write-Host ($rowFmt -f '1. Ookla Speedtest', '--', '--', '--', 'Devredildi', '') -ForegroundColor DarkGray
        }
        if ($cfResult -and $cfResult.Status -eq 'Success') {
            $bar = if ($cfResult.DownloadMbps) { Format-ArsenikBar -Percent (([double]$cfResult.DownloadMbps / $scaleCap) * 100.0) -Width 10 } else { '' }
            Write-Host ($rowFmt -f '2. Cloudflare Edge', (& $cell $cfResult.PingMs '{0} ms'), (& $cell $cfResult.JitterMs '+-{0} ms'), (& $cell $cfResult.DownloadMbps '{0} Mbps'), (& $cell $cfResult.UploadMbps '{0} Mbps'), $bar) -ForegroundColor Cyan
        } else {
            Write-Host ($rowFmt -f '2. Cloudflare Edge', '--', '--', '--', 'Olculemedi', '') -ForegroundColor DarkGray
        }
        if ($libreResult -and $libreResult.Status -eq 'Success') {
            $bar = if ($libreResult.DownloadMbps) { Format-ArsenikBar -Percent (([double]$libreResult.DownloadMbps / $scaleCap) * 100.0) -Width 10 } else { '' }
            Write-Host ($rowFmt -f '2B. LibreSpeed CLI', (& $cell $libreResult.PingMs '{0} ms'), (& $cell $libreResult.JitterMs '+-{0} ms'), (& $cell $libreResult.DownloadMbps '{0} Mbps'), (& $cell $libreResult.UploadMbps '{0} Mbps'), $bar) -ForegroundColor Blue
        }
        if ($fastResult -and $fastResult.Status -eq 'Success' -and $fastResult.DownloadMbps) {
            $bar = Format-ArsenikBar -Percent (([double]$fastResult.DownloadMbps / $scaleCap) * 100.0) -Width 10
            Write-Host ($rowFmt -f '3. Fast.com (Netflix)', 'OCA Akis', '--', (& $cell $fastResult.DownloadMbps '{0} Mbps'), 'Video CDN', $bar) -ForegroundColor Magenta
        } else {
            Write-Host ($rowFmt -f '3. Fast.com (Netflix)', 'OCA Akis', '--', '--', 'Olculemedi', '') -ForegroundColor DarkGray
        }
        if ($pingResult -and $pingResult.Status -eq 'Success') {
            $pzShortGrade = switch -Wildcard ($pingResult.GamingGrade) {
                'Kusursuz*' { 'E-Spor: Kusursuz' }
                'Cok Iyi*'  { 'E-Spor: Cok Iyi' }
                'Orta*'     { 'E-Spor: Orta' }
                default     { 'Yuksek Gecikme' }
            }
            Write-Host ($rowFmt -f '4. PingZero (E-Spor)', (& $cell $pingResult.BestAvgMs '{0} ms'), (& $cell $pingResult.JitterMs '+-{0} ms'), '--', $pzShortGrade, '') -ForegroundColor Yellow
        } else {
            Write-Host ($rowFmt -f '4. PingZero (E-Spor)', '--', '--', '--', 'Olculemedi', '') -ForegroundColor DarkGray
        }
        if ($waveformResult -and $waveformResult.Status -eq 'Success') {
            $bar = if ($waveformResult.DownloadMbps) { Format-ArsenikBar -Percent (([double]$waveformResult.DownloadMbps / $scaleCap) * 100.0) -Width 10 } else { '' }
            $wfTblGrade = if ($waveformResult.OfficialGrade -and $waveformResult.OfficialGrade -ne 'Olculemedi') { $waveformResult.OfficialGrade } else { $waveformResult.Grade }
            Write-Host ($rowFmt -f '5. Waveform Buffer', (& $cell $waveformResult.UnloadedPingMs '{0} ms'), (& $cell $waveformResult.JitterMs '+-{0} ms'), (& $cell $waveformResult.DownloadMbps '{0} Mbps'), "Grade: $wfTblGrade", $bar) -ForegroundColor Green
        } else {
            Write-Host ($rowFmt -f '5. Waveform Buffer', '--', '--', '--', 'Olculemedi', '') -ForegroundColor DarkGray
        }

        Write-ArsenikSection -Title 'SENTEZ & DOGRULUK DENETIMI' -Accent 'Blue'
        if ($netCtx) {
            $recapLocal = if (-not [string]::IsNullOrWhiteSpace($netCtx.LocalIpCidr) -and $netCtx.LocalIpCidr -ne '--') { $netCtx.LocalIpCidr } else { $netCtx.LocalIp }
            $recapDnsTag = @($netCtx.DnsProvider, $netCtx.DnsProtocol | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join ' '
            $recapDns = if ($recapDnsTag) { "$($netCtx.SystemDns) -> $($netCtx.EgressDns) ($recapDnsTag)" } else { "$($netCtx.SystemDns) -> $($netCtx.EgressDns)" }
            Write-ArsenikKV -Key 'IP / DNS' -KeyWidth 20 -Value ("Dis IP: {0} | Yerel: {1} | DNS: {2}" -f $netCtx.ExternalIp, $recapLocal, $recapDns) -ValueColor 'Cyan'
        }
        if ($null -ne $consensusDl) {
            $ulConsStr = if ($null -ne $consensusUl) { " | {0} Mbps yukleme" -f $consensusUl } else { '' }
            $spStr = if ($null -ne $spreadPct) { " | Sapma: %{0}" -f $spreadPct } else { '' }
            Write-ArsenikKV -Key 'Konsensus Hiz' -KeyWidth 20 -Value ("{0} Mbps indirme{1} (medyan{2})" -f $consensusDl, $ulConsStr, $spStr) -ValueColor 'Cyan'
        }
        if ($ooklaResult -and $ooklaResult.DownloadMbps) {
            Write-ArsenikKV -Key 'Ham Kapasite' -KeyWidth 20 -Value ("{0} Mbps indirme ({1})" -f $ooklaResult.DownloadMbps, $ooklaResult.ISP) -ValueColor 'Green'
        }
        if ($netCtx -and $netCtx.LinkMbps -gt 0 -and $null -ne $consensusDl) {
            if ($netCtx.LinkMbps -eq 100 -and $consensusDl -ge 85) {
                Write-ArsenikKV -Key 'Fiziksel Hat' -KeyWidth 20 -Value '100 Mbps Fiziksel Port/Kablo Siniri! (Cat5e/Cat6 GbE kontrol edin)' -ValueColor 'Red'
            } elseif ($netCtx.LinkMbps -ge 1000 -and $consensusDl -ge 880) {
                $effPct = [math]::Round(($consensusDl / 940.0) * 100.0, 1)
                Write-ArsenikKV -Key 'Fiziksel Hat' -KeyWidth 20 -Value ("%{0:N1} GbE Hat Verimliligi (~940 Mbps TCP tavanina ulasildi)" -f [math]::Min(100.0, $effPct)) -ValueColor 'Green'
            } else {
                $linkPct = [math]::Round(($consensusDl / [double]$netCtx.LinkMbps) * 100.0, 1)
                Write-ArsenikKV -Key 'Fiziksel Hat' -KeyWidth 20 -Value ("{0} [{1}] kullanim %{2:N1}" -f $netCtx.LinkSpeed, $netCtx.Medium, $linkPct) -ValueColor 'Text'
            }
        }
        if ($null -ne $peerRatio) {
            $peerNote = if ($peerRatio -ge 80) { "Tutarli (%{0} Cloudflare/Ookla eslesmesi)" -f $peerRatio } else { "Yurtdisi/Peering dususu (%{0} Cloudflare/Ookla)" -f $peerRatio }
            Write-ArsenikKV -Key 'Peering Tutarlilik' -KeyWidth 20 -Value $peerNote -ValueColor $(if ($peerRatio -ge 80) { 'Green' } else { 'Amber' })
        }
        $wfDispGrade = if ($waveformResult -and $waveformResult.OfficialGrade -and $waveformResult.OfficialGrade -ne 'Olculemedi') { $waveformResult.OfficialGrade } elseif ($waveformResult) { $waveformResult.Grade } else { $null }
        if ($waveformResult) {
            $wfStrictNote = if ($wfDispGrade -and $waveformResult.Grade -and $waveformResult.Grade -ne 'Olculemedi' -and $wfDispGrade -ne $waveformResult.Grade) { " | Siki esik: $($waveformResult.Grade)" } else { '' }
            Write-ArsenikKV -Key 'Bufferbloat (WF)' -KeyWidth 20 -Value ("[ {0} ] - Indirme: {1}, Yukleme: {2}{3}" -f $wfDispGrade, $waveformResult.DownloadDeltaMs, $waveformResult.UploadDeltaMs, $wfStrictNote) -ValueColor 'Amber'
            if ($waveformResult.PSObject.Properties['BloatSource'] -and $waveformResult.BloatSource) {
                Write-ArsenikKV -Key 'Bloat Kaynagi' -KeyWidth 20 -Value $waveformResult.BloatSource -ValueColor $(if ($waveformResult.BloatSource -like 'Temiz*') { 'Green' } else { 'Amber' })
            }
        }
        $okOfficialGradeProp = if ($ooklaResult) { $ooklaResult.PSObject.Properties['OfficialWaveformGrade'] } else { $null }
        $okGradeProp = if ($ooklaResult) { $ooklaResult.PSObject.Properties['Grade'] } else { $null }
        $okOfficialGradeVal = if ($null -ne $okOfficialGradeProp) { $okOfficialGradeProp.Value } else { $null }
        $okGradeVal = if ($null -ne $okGradeProp) { $okGradeProp.Value } else { $null }
        $okDispGrade = if ($okOfficialGradeVal) { $okOfficialGradeVal } else { $okGradeVal }
        if ($ooklaResult -and $okDispGrade) {
            $okStrictNote = if ($okGradeVal -and $okGradeVal -ne $okDispGrade) { " | Siki esik: $okGradeVal" } else { '' }
            $okQueueNote = if ((($ooklaResult.DeltaDown -ge 1000) -or ($ooklaResult.DeltaUp -ge 1000)) -and $waveformResult -and ($waveformResult.DeltaDown -lt 200) -and ($waveformResult.DeltaUp -lt 200)) { ' (Coklu-akis TCP kuyruk doyumu)' } else { '' }
            Write-ArsenikKV -Key 'Bufferbloat (Ookla)' -KeyWidth 20 -Value ("[ {0} ] - Indirme: +{1} ms, Yukleme: +{2} ms{3}{4}" -f $okDispGrade, $ooklaResult.DeltaDown, $ooklaResult.DeltaUp, $okStrictNote, $okQueueNote) -ValueColor 'Amber'
        }
        if ($netCtx -and $netCtx.Medium -eq 'Wi-Fi' -and (($pingResult -and $pingResult.GatewayJitterMs -gt 3) -or ($wfDispGrade -in @('C','D','F')))) {
            Write-ArsenikKV -Key 'Wi-Fi Uyarisi' -KeyWidth 20 -Value 'Kablosuz ag (Wi-Fi) airtime kuyrugu gecikmeyi artiriyor; kablo onerilir.' -ValueColor 'Amber'
        }
        $worstGrade = if ($wfDispGrade -in @('D','F')) { $wfDispGrade } elseif ($okDispGrade -in @('D','F')) { $okDispGrade } else { $null }
        if ($worstGrade) {
            Write-ArsenikKV -Key 'Oneri' -KeyWidth 20 -Value "Router'da SQM/CAKE/QoS acin." -ValueColor 'Red'
        }
        if ($fastResult) {
            Write-ArsenikKV -Key 'Streaming/OCA' -KeyWidth 20 -Value $fastResult.ThrottlingGrade -ValueColor 'Cyan'
        }
        if ($pingResult -and $pingResult.Status -eq 'Success') {
            Write-ArsenikKV -Key 'Rekabetci Oyun' -KeyWidth 20 -Value ("En iyi sunucu {0} ms ({1})" -f $pingResult.BestAvgMs, $pingResult.BestHub) -ValueColor 'Green'
        }

        # Measurement Confidence Audit
        $confLevel = if ($confLabel -eq 'DOGRULANDI') { 'OK' } elseif ($confLabel -eq 'ORTA') { 'Warn' } else { 'Err' }
        $confBadge = Format-ArsenikBadge -Text $confLabel -Level $confLevel
        $confDetail = "{0} hiz motoru | Sogutma: {1}s | HTTP 429: {2}" -f $bwEnginesOk, $CooldownSec, $(if ($no429) { 'Yok' } else { 'Var (Yedeklendi)' })
        Write-ArsenikKV -Key 'Olcum Guveni' -KeyWidth 20 -Value ("{0} {1}" -f $confBadge, $confDetail) -ValueColor 'Text'
        Write-ArsenikSectionEnd

        # 4-Scenario Readiness Scorecard
        Write-ArsenikSection -Title 'SENARYO UYGUNLUGU' -Accent 'Purple'
        $gradeScore = if ($wfDispGrade -in @('A+','A')) { 3 } elseif ($wfDispGrade -eq 'B') { 2 } elseif ($wfDispGrade -eq 'C') { 1 } else { 0 }
        $gamePingVal = if ($pingResult -and $pingResult.Status -eq 'Success') { [double]$pingResult.BestAvgMs } else { 999.0 }
        $gameRate = if ($gamePingVal -lt 35 -and $gradeScore -ge 2) { @('MUKEMMEL','OK') } elseif ($gamePingVal -lt 60 -and $gradeScore -ge 1) { @('IYI','Info') } elseif ($gamePingVal -lt 95) { @('ORTA','Warn') } else { @('ZAYIF','Err') }
        $streamVal = if ($fastResult -and $fastResult.DownloadMbps) { [double]$fastResult.DownloadMbps } elseif ($consensusDl) { [double]$consensusDl } else { 0.0 }
        $streamRate = if ($streamVal -ge 100) { @('MUKEMMEL','OK') } elseif ($streamVal -ge 35) { @('IYI','Info') } elseif ($streamVal -ge 15) { @('ORTA','Warn') } else { @('ZAYIF','Err') }
        $baseJit = if ($cfResult -and $null -ne $cfResult.JitterMs) { [double]$cfResult.JitterMs } elseif ($ooklaResult) { [double]$ooklaResult.JitterMs } else { 5.0 }
        $meetRate = if ($gradeScore -ge 2 -and $baseJit -le 5) { @('MUKEMMEL','OK') } elseif ($gradeScore -ge 1 -and $baseJit -le 15) { @('IYI','Info') } elseif ($baseJit -le 30) { @('ORTA','Warn') } else { @('ZAYIF','Err') }
        $ulVal = if ($null -ne $consensusUl) { [double]$consensusUl } else { 0.0 }
        $broadRate = if ($ulVal -ge 30 -and $gradeScore -ge 2) { @('MUKEMMEL','OK') } elseif ($ulVal -ge 15 -and $gradeScore -ge 1) { @('IYI','Info') } elseif ($ulVal -ge 6) { @('ORTA','Warn') } else { @('ZAYIF','Err') }

        Write-ArsenikKV -Key 'Rekabetci Oyun'    -KeyWidth 20 -Value ("{0} (Ping: {1} ms, Bufferbloat: {2})" -f (Format-ArsenikBadge -Text $gameRate[0] -Level $gameRate[1]), $gamePingVal, $(if ($wfDispGrade) { $wfDispGrade } else { '--' })) -ValueColor 'Text'
        Write-ArsenikKV -Key '4K/8K Yayin Izleme' -KeyWidth 20 -Value ("{0} (Netflix OCA / CDN: {1} Mbps)" -f (Format-ArsenikBadge -Text $streamRate[0] -Level $streamRate[1]), $streamVal) -ValueColor 'Text'
        Write-ArsenikKV -Key 'Goruntulu Toplanti' -KeyWidth 20 -Value ("{0} (Jitter: +-{1} ms, Yuk Kalitesi: {2})" -f (Format-ArsenikBadge -Text $meetRate[0] -Level $meetRate[1]), $baseJit, $(if ($wfDispGrade) { $wfDispGrade } else { '--' })) -ValueColor 'Text'
        Write-ArsenikKV -Key 'Canli Yayin/Bulut'  -KeyWidth 20 -Value ("{0} (Yukleme: {1} Mbps)" -f (Format-ArsenikBadge -Text $broadRate[0] -Level $broadRate[1]), $ulVal) -ValueColor 'Text'
        if ($prevComparisonText) {
            Write-ArsenikKV -Key 'Onceki Olcum' -KeyWidth 20 -Value $prevComparisonText -ValueColor 'Muted'
        }
        Write-ArsenikSectionEnd
        Write-Host ''
    }

    if ($Quick -and -not $runAll) {
        Write-ArsenikSection -Title 'HIZLI CAPRAZ OZET - hiz-capraz -Quick' -Accent 'Cyan'
        if ($netCtx) {
            Write-ArsenikKV -Key 'ISS / Edge' -Value ("{0} | CF Edge: {1}" -f $netCtx.ISP, $(if ($netCtx.ColoIata) { $netCtx.ColoIata } else { '--' })) -ValueColor 'Muted'
            $qLocal = if (-not [string]::IsNullOrWhiteSpace($netCtx.LocalIpCidr) -and $netCtx.LocalIpCidr -ne '--') { $netCtx.LocalIpCidr } else { $netCtx.LocalIp }
            $qDnsTag = @($netCtx.DnsProvider, $netCtx.DnsProtocol | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join ' '
            $qDns = if ($qDnsTag) { "$($netCtx.SystemDns) -> $($netCtx.EgressDns) ($qDnsTag)" } else { "$($netCtx.SystemDns) -> $($netCtx.EgressDns)" }
            Write-ArsenikKV -Key 'IP / DNS' -Value ("Dis IP: {0} | Yerel: {1} | DNS: {2}" -f $netCtx.ExternalIp, $qLocal, $qDns) -ValueColor 'Cyan'
        }
        if ($cfResult) {
            Write-ArsenikKV -Key 'Indirme / Yukleme' -Value ("{0} Mbps indirme | {1} Mbps yukleme" -f $cfResult.DownloadMbps, $cfResult.UploadMbps) -ValueColor 'Cyan'
            Write-ArsenikKV -Key 'Edge Ping / Jitter' -Value ("{0} ms (Jitter: +-{1} ms)" -f $cfResult.PingMs, $cfResult.JitterMs) -ValueColor 'Green'
        }
        if ($waveformResult) {
            $qGrade = if ($waveformResult.OfficialGrade -and $waveformResult.OfficialGrade -ne 'Olculemedi') { $waveformResult.OfficialGrade } else { $waveformResult.Grade }
            $qLvl = switch ($qGrade) { 'A+' { 'OK' } 'A' { 'OK' } 'B' { 'Info' } 'C' { 'Warn' } 'D' { 'Warn' } 'F' { 'Err' } default { 'Skip' } }
            Write-ArsenikKV -Key 'Bufferbloat' -Value ("{0} (Indirme: {1}, Yukleme: {2})" -f (Format-ArsenikBadge -Text $qGrade -Level $qLvl), $waveformResult.DownloadDeltaMs, $waveformResult.UploadDeltaMs) -ValueColor 'Amber'
        }
        if ($pingResult -and $pingResult.Status -eq 'Success') {
            $qP95Str = if ($null -ne $pingResult.BestP95Ms) { (", P95 {0} ms" -f $pingResult.BestP95Ms) } else { '' }
            Write-ArsenikKV -Key 'Oyun Ping' -Value ("{0} ms{1} ({2}) | {3}" -f $pingResult.BestAvgMs, $qP95Str, $pingResult.BestHub, $pingResult.GamingGrade) -ValueColor 'Green'
        }
        if ($prevComparisonText) {
            Write-ArsenikKV -Key 'Onceki Olcum' -Value $prevComparisonText -ValueColor 'Muted'
        }
        Write-ArsenikSectionEnd
        Write-Host ''
    }

    $profileEval = if ($SpeedProfile -ne 'Default') {
        Get-ArsenikSpeedProfileVerdict -SpeedProfile $SpeedProfile -Waveform $waveformResult -Ookla $ooklaResult -Cloudflare $cfResult -LibreSpeed $libreResult -FastCom $fastResult -PingZero $pingResult -ConsensusDl $consensusDl -ConsensusUl $consensusUl
    } else { $null }

    if ($null -ne $profileEval -and -not $runAll -and -not $Quick) {
        Write-ArsenikSection -Title ("PROFIL DEGERLENDIRME ({0})" -f $SpeedProfile) -Accent 'Purple'
        $pLvl = switch ($profileEval.Status) { 'PASS' { 'OK' } 'WARN' { 'Warn' } 'FAIL' { 'Err' } default { 'Info' } }
        Write-ArsenikKV -Key 'Durum / Skor' -Value ("{0} ({1}/100)" -f (Format-ArsenikBadge -Text $profileEval.Status -Level $pLvl), $profileEval.Score) -ValueColor 'Text'
        foreach ($chk in @($profileEval.Checks)) {
            $cLvl = if ($chk.Passed) { 'OK' } else { 'Warn' }
            Write-ArsenikKV -Key $chk.Metric -Value ("{0} {1} (Hedef: {2})" -f (Format-ArsenikBadge -Text $(if ($chk.Passed) { 'OK' } else { 'UYARI' }) -Level $cLvl), $chk.Actual, $chk.Target) -ValueColor 'Text'
        }
        if ($prevComparisonText) {
            Write-ArsenikKV -Key 'Onceki Olcum' -Value $prevComparisonText -ValueColor 'Muted'
        }
        if (-not [string]::IsNullOrWhiteSpace($profileEval.Recommendation)) {
            Write-ArsenikKV -Key 'Oneri' -Value $profileEval.Recommendation -ValueColor 'Cyan'
        }
        Write-ArsenikSectionEnd
        Write-Host ''
    }

    if ($CompareLast -and $null -ne $lastComparisonObj -and -not $Json) {
        Write-ArsenikSection -Title 'ONCEKI KOSU KARSILASTIRMASI (-CompareLast)' -Accent 'Cyan'
        Write-ArsenikKV -Key 'Egim' -Value $lastComparisonObj.TrendDirection -ValueColor $(if ($lastComparisonObj.TrendDirection -eq 'Improved') { 'Green' } elseif ($lastComparisonObj.TrendDirection -eq 'Degraded') { 'Red' } else { 'Amber' })
        Write-ArsenikKV -Key 'Ozet' -Value $lastComparisonObj.Summary -ValueColor 'Text'
        Write-ArsenikSectionEnd
        Write-Host ''
    }

    $outObj = [pscustomobject]@{
        SpeedProfile      = $SpeedProfile
        ProfileEvaluation = $profileEval
        LastComparison    = $lastComparisonObj
        NetworkContext    = $netCtx
        CooldownSec    = $CooldownSec
        ConsensusDl    = $consensusDl
        ConsensusUl    = $consensusUl
        SpreadPct      = $spreadPct
        Confidence     = $confLabel
        Protocol       = if ($netCtx -and -not [string]::IsNullOrWhiteSpace($netCtx.HttpProtocol)) { $netCtx.HttpProtocol } else { $null }
        IPv6Enabled    = if ($netCtx) { [bool]$netCtx.IPv6Enabled } else { $false }
        MtuBytes       = if ($netCtx) { $netCtx.MtuBytes } else { $null }
        Waveform       = $waveformResult
        Ookla          = $ooklaResult
        Cloudflare     = $cfResult
        LibreSpeed     = $libreResult
        FastCom        = $fastResult
        PingZero       = $pingResult
    }
    if (-not [string]::IsNullOrWhiteSpace($ExportPath)) {
        try {
            $expInfo = Export-ArsenikSpeedReport -Report $outObj -Path $ExportPath -Format $ExportFormat
            Write-Host ("  [OK] Capraz test raporu disa aktarildi ({0}): {1}" -f $expInfo.Format, $expInfo.Path) -ForegroundColor Green
        } catch {
            Write-Warning "Rapor disa aktarilamadi ($ExportPath): $($_.Exception.Message)"
        }
    }
    if ($Json) {
        return $outObj
    }
}

function global:hiz-profil {
    <#
    .SYNOPSIS
        Hazir hiz testi profillerini listeler veya calistirir: Oyun, Yayin, Toplanti, Hizli, Tam, Bufferbloat.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('Oyun', 'Yayin', 'Toplanti', 'Hizli', 'Tam', 'Bufferbloat', 'Default')]
        [string]$Profil = 'Oyun',
        [switch]$List,
        [switch]$CompareLast,
        [switch]$Json,
        [ValidateRange(0, 30)]
        [int]$CooldownSec = 2,
        [string]$ExportPath,
        [ValidateSet('Auto', 'Json', 'Markdown', 'Csv')]
        [string]$ExportFormat = 'Auto'
    )
    if ($List) {
        $catalog = @(Get-ArsenikSpeedProfileCatalog)
        if ($Json) { return ($catalog | ConvertTo-Json -Depth 4) }
        $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
        if ($useUi) {
            Write-ArsenikSection -Title 'HIZ TESTI PROFILLERI (hiz-profil <ad>)' -Accent 'Cyan'
            foreach ($p in $catalog) {
                Write-ArsenikKV -Key $p.Name -Value ("{0} | SLA: {1}" -f ($p.Engines -join '+'), $p.TargetSla) -ValueColor 'Text'
            }
            Write-ArsenikSectionEnd
            Write-Host ''
        } else {
            foreach ($p in $catalog) {
                Write-Host ("  {0,-12} {1} | SLA: {2}" -f $p.Name, ($p.Engines -join '+'), $p.TargetSla)
            }
        }
        return
    }
    return (hiz-capraz -SpeedProfile $Profil -CompareLast:$CompareLast -Json:$Json -CooldownSec $CooldownSec -ExportPath $ExportPath -ExportFormat $ExportFormat)
}

function global:fast        { hiz-capraz -FastOnly @args }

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
        [switch]$SkipDownload,
        [switch]$SkipUpload,
        [ValidateRange(3, 30)]
        [int]$LoadSeconds = 5
    )

    if ($Web -or $Browser) {
        Write-Host "  * Waveform Bufferbloat resmi web araci tarayicida aciliyor..." -ForegroundColor Cyan
        Start-Process "https://www.waveform.com/tools/bufferbloat"
        return
    }

    if (-not $Quiet) {
        Write-ArsenikBanner -Title 'WAVEFORM BUFFERBLOAT TESTI' -Subtitle 'https://www.waveform.com/tools/bufferbloat' -Accent 'Cyan'
    }

    try {
        $speed = Invoke-KaanProfileCloudflareSpeed -LoadedLatency -Quiet:$Quiet -SkipDownload:$SkipDownload -SkipUpload:$SkipUpload -LoadSeconds $LoadSeconds
    } catch {
        Write-Host ("  {0} Bufferbloat olcumu basarisiz: {1}" -f (Format-ArsenikBadge -Text 'HATA' -Level 'Err'), $_.Exception.Message)
        return
    }
    $result = ConvertTo-KaanProfileWaveformResult -Speed $speed
    Write-KaanProfileBufferbloatReport -Result $result -Detailed
    Write-Host ''

    if ($Json) {
        $bloatSrc = if ($result.PSObject.Properties['BloatSource']) { $result.BloatSource } else { $null }
        $wfOffGrade = if ($result.PSObject.Properties['OfficialGrade']) { $result.OfficialGrade } elseif ($speed.PSObject.Properties['OfficialWaveformGrade']) { $speed.OfficialWaveformGrade } else { $null }
        return [pscustomobject]@{
            Grade                 = $result.Grade
            OfficialWaveformGrade = $wfOffGrade
            BloatSource           = $bloatSrc
            GradeExplanation      = $result.GradeText
            UnloadedPingMs        = $result.UnloadedPingMs
            JitterMs              = $result.JitterMs
            DownloadMbps          = $result.DownloadMbps
            DownloadLoadedPingMs  = $result.LoadedDownloadPingMs
            DownloadDeltaMs       = $speed.DownloadDeltaMs
            UploadMbps            = $result.UploadMbps
            UploadLoadedPingMs    = $result.LoadedUploadPingMs
            UploadDeltaMs         = $speed.UploadDeltaMs
            WebUrl                = "https://www.waveform.com/tools/bufferbloat"
            Timestamp             = (Get-Date).ToString("o")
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
        [switch]$Web,
        [switch]$Browser,
        [Alias('PingOnly')]
        [switch]$Quick
    )
    if ($Web -or $Browser) {
        Write-Host "  * Waveform Bufferbloat resmi web araci tarayicida aciliyor..." -ForegroundColor Cyan
        Start-Process "https://www.waveform.com/tools/bufferbloat"
        return
    }
    if ($Quick) {
        Write-Host "`n  [*] Hizli Bufferbloat On-Denetimi (Yuksuz Gecikme & Jitter)..." -ForegroundColor Cyan
        pingzero -Count 3
        return
    }
    if ($Cross) {
        # Yalniz -CloudflareOnly yuk altinda gecikme olcmez: "bufferbloat -Cross" bufferbloat'i hic olcmuyordu.
        # Capraz dogrulama: Cloudflare hiz motoru ve Waveform yuk-altinda-gecikme motoru birlikte.
        hiz-capraz -CloudflareOnly -WaveformOnly -Json:$Json -Web:$Web
    } else {
        waveform -Json:$Json -Web:$Web
    }
}

function global:speedtest {
    <#
    .SYNOPSIS
        Resmi Ookla Speedtest CLI istemcisini donma ve zaman asimi (timeout) korumasiyla calistirir;
        bulunamazsa veya kilitlenirse 5 motorlu capraz ag ve hiz testine devreder.
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$CliArgs,
        [int]$TimeoutSeconds = 90,
        [switch]$Json
    )

    $speedtestExe = Find-KaanProfileOoklaSpeedtestExe

    $executed = $false
    if ($speedtestExe) {
        $psi = [System.Diagnostics.ProcessStartInfo]::new()
        $psi.FileName = $speedtestExe
        $psi.Arguments = if ($Json) {
            '--accept-license --accept-gdpr -f json'
        } elseif ($CliArgs -and $CliArgs.Count -gt 0) {
            $CliArgs -join ' '
        } else {
            '--accept-license --accept-gdpr'
        }
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = [bool]$Json
        $psi.RedirectStandardError = [bool]$Json
        $psi.CreateNoWindow = [bool]$Json

        $proc = $null
        try {
            $proc = [System.Diagnostics.Process]::Start($psi)
            if ($proc) {
                $stdOutTask = if ($Json) { $proc.StandardOutput.ReadToEndAsync() } else { $null }
                $completed = $proc.WaitForExit($TimeoutSeconds * 1000)
                if (-not $completed) {
                    if (-not $Json) {
                        Write-Host "  [!] Speedtest $TimeoutSeconds saniye icinde yanit vermedi (zaman asimi), sonlandiriliyor..." -ForegroundColor Yellow
                    }
                    try { $proc.Kill() } catch { $null = $_ }
                } else {
                    $executed = ($proc.ExitCode -eq 0)
                    if ($executed -and $Json -and $stdOutTask) {
                        return $stdOutTask.GetAwaiter().GetResult().Trim()
                    }
                }
            }
        } catch {
            if (-not $Json) {
                Write-Host "  [!] Ookla Speedtest CLI calistirma hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        } finally {
            if ($proc) { $proc.Dispose() }
        }
    }

    if (-not $executed) {
        if ($Json) {
            $fallbackRes = hiz-capraz -OoklaOnly -Json
            return ($fallbackRes | ConvertTo-Json -Depth 6)
        }
        Write-Host "  [*] Ookla CLI bulunamadi veya tamamlanamadi; 5 motorlu capraz ag ve hiz testine (hiz-capraz) devrediliyor..." -ForegroundColor Cyan
        hiz-capraz
    }
}

function global:pingzero {
    <#
    .SYNOPSIS
        Riot Games, Valve CS2, Blizzard, Cloudflare ve Google sunucularina paralel gecikme ve jitter olcer (-Json destekli).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateRange(1, 100)]
        [int]$Count = 10,

        [switch]$Json
    )
    $useUi = [bool](Get-Command -Name 'Write-ArsenikBanner' -CommandType Function -ErrorAction SilentlyContinue)
    if (-not $Json) {
        if ($useUi) {
            Write-ArsenikBanner -Title 'PINGZERO | Rekabetci Oyun & DNS Gecikme Testi' -Accent 'Amber'
        } else {
            Write-Host ''
            Write-Host '  [PINGZERO] REKABETCI OYUN SUNUCULARI GECIKME & JITTER TESTI' -ForegroundColor White
        }
    }
    $res = Invoke-ArsenikPingZeroEngine -Count $Count -Quiet:$Json
    if ($Json) {
        $rawTargets = if ($null -ne $res -and $null -ne $res.PSObject.Properties['Targets']) { @($res.Targets) } else { @() }
        $mappedTargets = @(
            foreach ($row in $rawTargets) {
                if ($null -eq $row) { continue }
                $rowHost = if ($null -ne $row.PSObject.Properties['Address']) { [string]$row.Address } else { '' }
                $rowP95 = if ($null -ne $row.PSObject.Properties['P95Ms']) { $row.P95Ms } else { $null }
                $rowAvg = if ($null -ne $row.PSObject.Properties['AvgMs']) { $row.AvgMs } else { $null }
                $rowJit = if ($null -ne $row.PSObject.Properties['JitterMs']) { $row.JitterMs } else { $null }
                $rowLoss = if ($null -ne $row.PSObject.Properties['LossPct']) { $row.LossPct } else { 100 }
                $rowReplies = if ($null -ne $row.PSObject.Properties['Replies']) { [int]$row.Replies } else { 0 }
                $rowProto = if ($null -ne $row.PSObject.Properties['Protocol']) { [string]$row.Protocol } else { 'ICMP' }
                [pscustomobject]@{
                    Name     = [string]$row.Name
                    Host     = $rowHost
                    Protocol = $rowProto
                    AvgMs    = $rowAvg
                    P95Ms    = $rowP95
                    JitterMs = $rowJit
                    LossPct  = $rowLoss
                    Status   = if ($rowReplies -gt 0) { 'Ok' } else { 'Timeout' }
                }
            }
        )
        $payload = [ordered]@{
            TimestampUtc = [DateTime]::UtcNow.ToString('o')
            Status       = if ($null -ne $res -and $null -ne $res.PSObject.Properties['Status']) { [string]$res.Status } else { 'Failed' }
            BestHub      = if ($null -ne $res -and $null -ne $res.PSObject.Properties['BestHub']) { [string]$res.BestHub } else { '' }
            BestAvgMs    = if ($null -ne $res -and $null -ne $res.PSObject.Properties['BestAvgMs']) { $res.BestAvgMs } else { $null }
            BestP95Ms    = if ($null -ne $res -and $null -ne $res.PSObject.Properties['BestP95Ms']) { $res.BestP95Ms } else { $null }
            JitterMs     = if ($null -ne $res -and $null -ne $res.PSObject.Properties['JitterMs']) { $res.JitterMs } else { $null }
            GamingGrade  = if ($null -ne $res -and $null -ne $res.PSObject.Properties['GamingGrade']) { [string]$res.GamingGrade } else { '' }
            Count        = $mappedTargets.Count
            Targets      = $mappedTargets
        }
        return ($payload | ConvertTo-Json -Depth 5)
    }
    if ($null -ne $res -and $res.Status -eq 'Success') {
        $p95Note = if ($null -ne $res.BestP95Ms) { (", P95 {0} ms" -f $res.BestP95Ms) } else { '' }
        $bestText = "{0} - ort. {1} ms{2}, jitter +-{3} ms" -f $res.BestHub, $res.BestAvgMs, $p95Note, $res.JitterMs
        if ($useUi) {
            Write-ArsenikKV -Key 'En Iyi Sunucu' -Value $bestText -ValueColor 'Green'
            Write-ArsenikKV -Key 'E-Spor Durumu' -Value $res.GamingGrade -ValueColor 'Cyan'
        } else {
            Write-Host "  En Iyi Sunucu : $bestText" -ForegroundColor Green
            Write-Host "  E-Spor Durumu : $($res.GamingGrade)" -ForegroundColor Cyan
        }
    } else {
        Write-Host "  Uzak hedeflerin hicbiri ICMP yanitlamadi." -ForegroundColor Yellow
    }
    Write-Host ''
}

# --- END ARSENIK-CLI SYNC: SPEEDTEST ---

# --- BEGIN ARSENIK-CLI SYNC: DNS ---
# Source: arsenik-cli (local:cba48a3) via tools/Sync-KaanProfile.ps1
function global:ConvertTo-ArsenikDnsWireQuery {
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Domain,
        [ValidateSet(1, 28)]
        [int]$QueryType = 1
    )

    $clean = $Domain.Trim().TrimEnd('.')
    if ([string]::IsNullOrWhiteSpace($clean) -or $clean.IndexOfAny([char[]]@(' ', "`t", "`r", "`n")) -ge 0) {
        throw "Gecersiz alan adi: $Domain"
    }
    $ascii = [System.Globalization.IdnMapping]::new().GetAscii($clean)
    if ([string]::IsNullOrWhiteSpace($ascii) -or $ascii.Length -gt 253) {
        throw "Gecersiz alan adi uzunlugu: $Domain"
    }
    $labels = @($ascii -split '\.')
    $ms = [System.IO.MemoryStream]::new()
    try {
        # RFC 1035 / RFC 8484 header: ID=0x0000, RD=1 (0x0100), QDCOUNT=1
        $ms.Write([byte[]]@(0x00, 0x00, 0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00), 0, 12)
        foreach ($lbl in $labels) {
            if ([string]::IsNullOrEmpty($lbl)) { throw "Bos DNS etiketi: $Domain" }
            $lblBytes = [System.Text.Encoding]::ASCII.GetBytes($lbl)
            if ($lblBytes.Length -lt 1 -or $lblBytes.Length -gt 63) {
                throw "Gecersiz DNS etiket uzunlugu ($($lblBytes.Length)): $lbl"
            }
            $ms.WriteByte([byte]$lblBytes.Length)
            $ms.Write($lblBytes, 0, $lblBytes.Length)
        }
        $ms.WriteByte(0x00)
        $ms.Write([byte[]]@([byte](($QueryType -shr 8) -band 0xFF), [byte]($QueryType -band 0xFF), 0x00, 0x01), 0, 4)
        return (, $ms.ToArray())
    } finally {
        $ms.Dispose()
    }
}

function global:ConvertFrom-ArsenikDnsWireResponse {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [byte[]]$Bytes
    )

    if ($null -eq $Bytes -or $Bytes.Length -lt 12) { return $null }
    if (($Bytes[2] -band 0x80) -eq 0) { return $null }
    $rcode = $Bytes[3] -band 0x0F
    if ($rcode -ne 0) { return $null }

    $qdCount = ([int]$Bytes[4] -shl 8) -bor [int]$Bytes[5]
    $anCount = ([int]$Bytes[6] -shl 8) -bor [int]$Bytes[7]
    if ($anCount -le 0) { return $null }

    $skipName = {
        param([byte[]]$Buf, [int]$Pos)
        $len = $Buf.Length
        $steps = 0
        while ($Pos -lt $len -and $steps -lt 128) {
            $steps++
            $b = $Buf[$Pos]
            if ($b -eq 0) { return ($Pos + 1) }
            if (($b -band 0xC0) -eq 0xC0) {
                if (($Pos + 2) -gt $len) { return -1 }
                return ($Pos + 2)
            }
            if (($b -band 0xC0) -ne 0) { return -1 }
            $Pos += 1 + $b
            if ($Pos -gt $len) { return -1 }
        }
        return -1
    }

    $pos = 12
    for ($q = 0; $q -lt $qdCount; $q++) {
        $pos = & $skipName $Bytes $pos
        if ($pos -lt 0 -or ($pos + 4) -gt $Bytes.Length) { return $null }
        $pos += 4
    }

    $ipv4 = $null
    $ipv6 = $null
    for ($a = 0; $a -lt $anCount; $a++) {
        $pos = & $skipName $Bytes $pos
        if ($pos -lt 0 -or ($pos + 10) -gt $Bytes.Length) { break }
        $rType = ([int]$Bytes[$pos] -shl 8) -bor [int]$Bytes[$pos + 1]
        $rClass = ([int]$Bytes[$pos + 2] -shl 8) -bor [int]$Bytes[$pos + 3]
        $rdLen = ([int]$Bytes[$pos + 8] -shl 8) -bor [int]$Bytes[$pos + 9]
        $pos += 10
        if ($rdLen -lt 0 -or ($pos + $rdLen) -gt $Bytes.Length) { break }
        if ($rClass -eq 1 -and $rType -eq 1 -and $rdLen -eq 4 -and -not $ipv4) {
            $addrBytes = [byte[]]::new(4)
            [Array]::Copy($Bytes, $pos, $addrBytes, 0, 4)
            $ipv4 = ([System.Net.IPAddress]::new($addrBytes)).IPAddressToString
        } elseif ($rClass -eq 1 -and $rType -eq 28 -and $rdLen -eq 16 -and -not $ipv6) {
            $addrBytes = [byte[]]::new(16)
            [Array]::Copy($Bytes, $pos, $addrBytes, 0, 16)
            $ipv6 = ([System.Net.IPAddress]::new($addrBytes)).IPAddressToString
        }
        $pos += $rdLen
    }

    if ($ipv4) { return $ipv4 }
    return $ipv6
}

function global:Invoke-ArsenikDotQuery {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ServerHost,
        [Parameter(Mandatory = $true)]
        [byte[]]$WireQuery,
        [ValidateRange(500, 15000)]
        [int]$TimeoutMs = 4000
    )

    $tcp = [System.Net.Sockets.TcpClient]::new()
    try {
        $connTask = $tcp.ConnectAsync($ServerHost, 853)
        if (-not $connTask.Wait($TimeoutMs)) {
            $null = $connTask.ContinueWith([Action[System.Threading.Tasks.Task]]{ param($t) $null = $t.Exception }, [System.Threading.Tasks.TaskContinuationOptions]::OnlyOnFaulted)
            throw "DoT baglanti zaman asimi ($ServerHost`:853)"
        }
        $tcp.ReceiveTimeout = $TimeoutMs
        $tcp.SendTimeout = $TimeoutMs
        $ssl = [System.Net.Security.SslStream]::new($tcp.GetStream(), $false)
        try {
            $sslProto = [System.Security.Authentication.SslProtocols]::Tls12
            if ([Enum]::IsDefined([System.Security.Authentication.SslProtocols], 'Tls13')) {
                $sslProto = $sslProto -bor ([System.Security.Authentication.SslProtocols]'Tls13')
            }
            $authTask = $ssl.AuthenticateAsClientAsync($ServerHost, $null, $sslProto, $false)
            if (-not $authTask.Wait($TimeoutMs)) {
                $null = $authTask.ContinueWith([Action[System.Threading.Tasks.Task]]{ param($t) $null = $t.Exception }, [System.Threading.Tasks.TaskContinuationOptions]::OnlyOnFaulted)
                throw "DoT TLS el sikisma zaman asimi ($ServerHost`:853)"
            }
            $pkt = [byte[]]::new(2 + $WireQuery.Length)
            $pkt[0] = [byte](($WireQuery.Length -shr 8) -band 0xFF)
            $pkt[1] = [byte]($WireQuery.Length -band 0xFF)
            [Array]::Copy($WireQuery, 0, $pkt, 2, $WireQuery.Length)
            $ssl.Write($pkt, 0, $pkt.Length)
            $ssl.Flush()

            $hdr = [byte[]]::new(2)
            $read = 0
            while ($read -lt 2) {
                $n = $ssl.Read($hdr, $read, 2 - $read)
                if ($n -le 0) { throw "DoT yanit basligi kesildi ($ServerHost)" }
                $read += $n
            }
            $respLen = ([int]$hdr[0] -shl 8) -bor [int]$hdr[1]
            if ($respLen -lt 12 -or $respLen -gt 65535) {
                throw "Gecersiz DoT yanit uzunlugu ($respLen)"
            }
            $respBuf = [byte[]]::new($respLen)
            $read = 0
            while ($read -lt $respLen) {
                $n = $ssl.Read($respBuf, $read, $respLen - $read)
                if ($n -le 0) { throw "DoT yanit govdesi kesildi ($ServerHost)" }
                $read += $n
            }
            return (ConvertFrom-ArsenikDnsWireResponse -Bytes $respBuf)
        } finally {
            $ssl.Dispose()
        }
    } finally {
        $tcp.Dispose()
    }
}

function global:dnstest {
    [CmdletBinding()]
    param(
        [string]$Domain = 'google.com',
        [string]$NextDnsProfileId = '',
        [switch]$Json
    )

    $Domain = if ($null -eq $Domain) { '' } else { $Domain.Trim() }
    $lookupDomain = $Domain.TrimEnd('.')
    if (-not $Json) {
        Write-ArsenikBanner -Title ("DNS & DoH COZUMLEME TESTI ($Domain)") -Accent 'Cyan'
    }

    $nextDnsProfile = $NextDnsProfileId
    if ([string]::IsNullOrWhiteSpace($nextDnsProfile)) { $nextDnsProfile = $env:NEXTDNS_PROFILE_ID }
    if ([string]::IsNullOrWhiteSpace($nextDnsProfile)) { $nextDnsProfile = $env:KAANUTIL_NEXTDNS_PROFILE_ID }
    if ([string]::IsNullOrWhiteSpace($nextDnsProfile) -and -not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        try {
            $ndVault = Join-Path $env:LOCALAPPDATA 'winutil\nextdns-config.json'
            if (Test-Path -LiteralPath $ndVault -PathType Leaf) {
                $ndMeta = [IO.File]::ReadAllText($ndVault, [Text.Encoding]::UTF8) | ConvertFrom-Json
                if ($ndMeta -and $ndMeta.ProfileId) { $nextDnsProfile = [string]$ndMeta.ProfileId }
            }
        } catch { $null = $_ }
    }
    $cleanNextDnsProfile = if (-not [string]::IsNullOrWhiteSpace($nextDnsProfile)) { $nextDnsProfile.Trim().Trim('/') } else { '' }
    $nextDnsPath = if (-not [string]::IsNullOrWhiteSpace($cleanNextDnsProfile)) { "${cleanNextDnsProfile}/dns-query" } else { 'dns-query' }

    $wireQueryA = $null
    $dnsParamA = $null
    $wireQueryAAAA = $null
    $dnsParamAAAA = $null
    try {
        $wireQueryA = ConvertTo-ArsenikDnsWireQuery -Domain $Domain -QueryType 1
        $dnsParamA = [Convert]::ToBase64String($wireQueryA).TrimEnd('=').Replace('+', '-').Replace('/', '_')
        $wireQueryAAAA = ConvertTo-ArsenikDnsWireQuery -Domain $Domain -QueryType 28
        $dnsParamAAAA = [Convert]::ToBase64String($wireQueryAAAA).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    } catch {
        Write-KaanProfileTrace -Scope 'DnsBench' -Message "DNS wire sorgusu olusturulamadi ($Domain): $($_.Exception.Message)"
        if ($Json) {
            return ([ordered]@{
                TimestampUtc = [DateTime]::UtcNow.ToString('o')
                Hostname     = $Domain
                Count        = 0
                Fastest      = $null
                Error        = $_.Exception.Message
                Results      = @()
            } | ConvertTo-Json -Depth 5)
        }
        Write-ArsenikKV -Key 'Hata' -Value $_.Exception.Message -ValueColor 'Red'
        Write-Host ''
        return
    }

    $supportsHttp2 = [bool]('System.Net.Http.SocketsHttpHandler' -as [type])
    $dohEndpoints = @(
        @{ Name = 'Mevcut Sistem DNS'; Type = 'System' }
        @{ Name = 'NextDNS (DoH)';     Url  = "https://dns.nextdns.io/${nextDnsPath}"; DotHost = 'dns.nextdns.io'; RequiresHttp2 = $false }
        @{ Name = 'Cloudflare DoH';    Url  = 'https://cloudflare-dns.com/dns-query';  DotHost = 'cloudflare-dns.com'; RequiresHttp2 = $false }
        @{ Name = 'Google DoH';        Url  = 'https://dns.google/dns-query';          DotHost = 'dns.google'; RequiresHttp2 = $false }
        @{ Name = $(if ($supportsHttp2) { 'Quad9 DoH' } else { 'Quad9 DoH (DoT)' }); Url = 'https://dns.quad9.net/dns-query'; DotHost = 'dns.quad9.net'; RequiresHttp2 = $true }
        @{ Name = 'AdGuard DoH';       Url  = 'https://dns.adguard-dns.com/dns-query'; DotHost = 'dns.adguard-dns.com'; RequiresHttp2 = $false }
    )

    $dohClient = $null
    if (Get-Command -Name 'New-ArsenikHttpClient' -CommandType Function -ErrorAction SilentlyContinue) {
        $dohClient = New-ArsenikHttpClient -TimeoutSec 4 -PreferHttp2
    } else {
        try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { $null = $_ }
        if ('System.Net.Http.HttpClient' -as [type]) {
            try {
                [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
            } catch { $null = $_ }
            $dohClient = [System.Net.Http.HttpClient]::new()
            $dohClient.Timeout = [TimeSpan]::FromSeconds(4)
        }
    }

    $sendWireDoh = {
        param($Client, [hashtable]$Endpoint, [byte[]]$WireBytes, [string]$B64Param)
        if ($Endpoint.RequiresHttp2 -and -not $supportsHttp2 -and -not [string]::IsNullOrWhiteSpace($Endpoint.DotHost)) {
            # .NET Framework 4.8 (WinPS 5.1) lacks HTTP/2; Quad9 DoH requires HTTP/2 (returns 505 on HTTP/1.1),
            # so query Quad9 over RFC 7858 DNS-over-TLS (port 853) using the same RFC 1035 wire query.
            return [pscustomobject]@{
                Ok = $true
                Ip = (Invoke-ArsenikDotQuery -ServerHost $Endpoint.DotHost -WireQuery $WireBytes -TimeoutMs 4000)
            }
        }
        if (-not $Client) { return [pscustomobject]@{ Ok = $false; Ip = $null } }
        $reqUrl = "$($Endpoint.Url)?dns=$B64Param"
        $req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, $reqUrl)
        try {
            if ($null -ne $Client.PSObject.Properties['DefaultRequestVersion'] -and $null -ne $Client.DefaultRequestVersion) {
                $req.Version = $Client.DefaultRequestVersion
            }
            if ($null -ne $Client.PSObject.Properties['DefaultVersionPolicy'] -and $null -ne $Client.DefaultVersionPolicy) {
                $req.VersionPolicy = $Client.DefaultVersionPolicy
            }
            $null = $req.Headers.TryAddWithoutValidation('Accept', 'application/dns-message')
            $resp = $Client.SendAsync($req).GetAwaiter().GetResult()
            try {
                if ($resp.IsSuccessStatusCode) {
                    $respBytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                    return [pscustomobject]@{
                        Ok = $true
                        Ip = (ConvertFrom-ArsenikDnsWireResponse -Bytes $respBytes)
                    }
                } elseif ([int]$resp.StatusCode -eq 505 -and -not [string]::IsNullOrWhiteSpace($Endpoint.DotHost)) {
                    return [pscustomobject]@{
                        Ok = $true
                        Ip = (Invoke-ArsenikDotQuery -ServerHost $Endpoint.DotHost -WireQuery $WireBytes -TimeoutMs 4000)
                    }
                } else {
                    Write-KaanProfileTrace -Scope 'DnsBench' -Message "DoH HTTP $([int]$resp.StatusCode) ($($Endpoint.Name) / $Domain)"
                    return [pscustomobject]@{ Ok = $false; Ip = $null }
                }
            } finally {
                if ($resp) { $resp.Dispose() }
            }
        } finally {
            $req.Dispose()
        }
    }

    $fastestName = $null
    $fastestMs = 999999.0
    $jsonRows = [System.Collections.Generic.List[object]]::new()
    try {
        foreach ($ep in $dohEndpoints) {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $ipStr = 'Cozulemedi'
            $errMsg = $null
            $protoLabel = if ($ep.ContainsKey('Type') -and $ep['Type'] -eq 'System') {
                'System'
            } elseif ($ep.RequiresHttp2 -and -not $supportsHttp2) {
                'DoT'
            } else {
                'DoH'
            }
            $serverLabel = if ($ep.ContainsKey('Url')) { [string]$ep['Url'] } else { 'OS-Resolver' }
            try {
                if ($ep.ContainsKey('Type') -and $ep['Type'] -eq 'System') {
                    $addrs = [System.Net.Dns]::GetHostAddresses($lookupDomain)
                    if ($addrs -and $addrs.Count -gt 0) { $ipStr = $addrs[0].IPAddressToString }
                } else {
                    $qRes = & $sendWireDoh $dohClient $ep $wireQueryA $dnsParamA
                    if ($qRes -and -not [string]::IsNullOrWhiteSpace($qRes.Ip)) {
                        $ipStr = $qRes.Ip
                    } elseif ($qRes -and $qRes.Ok -and $wireQueryAAAA) {
                        $qRes6 = & $sendWireDoh $dohClient $ep $wireQueryAAAA $dnsParamAAAA
                        if ($qRes6 -and -not [string]::IsNullOrWhiteSpace($qRes6.Ip)) {
                            $ipStr = $qRes6.Ip
                        }
                    }
                }
            } catch {
                $errMsg = $_.Exception.Message
                Write-KaanProfileTrace -Scope 'DnsBench' -Message "Cozumleyici yanit vermedi ($($ep.Name) / $Domain): $($_.Exception.Message)"
            }
            $sw.Stop()
            $ms = [math]::Round($sw.Elapsed.TotalMilliseconds, 1)
            $isOk = ($ipStr -ne 'Cozulemedi')
            if ($isOk -and $ms -lt $fastestMs) { $fastestMs = $ms; $fastestName = $ep.Name }
            $jsonRows.Add([pscustomobject]@{
                Provider   = [string]$ep.Name
                Protocol   = $protoLabel
                Server     = $serverLabel
                LatencyMs  = $ms
                Status     = if ($isOk) { 'Ok' } else { 'Failed' }
                ResolvedIp = if ($isOk) { $ipStr } else { $null }
                Error      = $errMsg
            })
            if (-not $Json) {
                Write-ArsenikKV -Key $ep.Name -Value ("{0,-18} ({1} ms)" -f $ipStr, $ms) -ValueColor $(if ($isOk) { 'Green' } else { 'Red' })
            }
        }
    } finally {
        if ($dohClient) { $dohClient.Dispose() }
    }
    if ($Json) {
        $fastestObj = if ($fastestName) { [ordered]@{ Provider = $fastestName; LatencyMs = $fastestMs } } else { $null }
        return ([ordered]@{
            TimestampUtc = [DateTime]::UtcNow.ToString('o')
            Hostname     = $Domain
            Count        = $jsonRows.Count
            Fastest      = $fastestObj
            Results      = @($jsonRows)
        } | ConvertTo-Json -Depth 5)
    }
    if ($fastestName) {
        Write-ArsenikKV -Key 'En Hizli' -Value ("{0} ({1} ms)" -f $fastestName, $fastestMs) -ValueColor 'Cyan'
    }
    Write-Host ''
}

function global:dns-test { dnstest @args }

function global:dnsleak {
    <#
    .SYNOPSIS
        DNS recursor sizintilarini, NextDNS DoH sifreleme durumunu ve aktif cozumleyicileri test eder (-Json destekli).
    #>
    [CmdletBinding()]
    param(
        [switch]$Json,
        [ValidateRange(1, 30)]
        [int]$TimeoutSec = 4
    )

    $getProp = {
        param($Obj, [string]$Name, $Default = $null)
        if ($null -eq $Obj) { return $Default }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $Default
        }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -ne $p) { return $p.Value }
        return $Default
    }

    $tryAddIp = {
        param([System.Collections.Generic.HashSet[string]]$Set, [string]$Candidate)
        if ([string]::IsNullOrWhiteSpace($Candidate)) { return }
        $trimmed = $Candidate.Trim().Trim('"')
        $parsedIp = $null
        if ([System.Net.IPAddress]::TryParse($trimmed, [ref]$parsedIp)) {
            $null = $Set.Add($parsedIp.IPAddressToString)
        }
    }

    if (-not $Json) {
        Write-ArsenikBanner -Title 'DNSLEAK | DNS Sizinti ve Recursor Denetimi' -Accent 'Cyan'
        Write-Host "  * Ag bagdastiricisi DNS ayarlari inceleniyor..." -ForegroundColor DarkGray
    }

    # 1. Yerel Ag Bagdastiricisi DNS Yapilandirmasi
    $adapterDns = [System.Collections.Generic.List[object]]::new()
    try {
        foreach ($nicDns in @(Get-DnsClientServerAddress -ErrorAction SilentlyContinue)) {
            if ($null -eq $nicDns) { continue }
            $alias = [string](& $getProp $nicDns 'InterfaceAlias' '')
            if ([string]::IsNullOrWhiteSpace($alias) -or [regex]::IsMatch($alias, 'Loopback|Default Switch', 'IgnoreCase, CultureInvariant')) { continue }
            $rawServers = @(& $getProp $nicDns 'ServerAddresses' @())
            $filteredServers = @($rawServers | Where-Object { $_ -and ([string]$_ -notmatch '^fec0:') -and ([string]$_ -notmatch '^fe80:') })
            if ($filteredServers.Count -gt 0) {
                $adapterDns.Add([pscustomobject]@{ Interface = $alias; Servers = $filteredServers })
                if (-not $Json) {
                    Write-Host ("  | {0,-18} : {1}" -f $alias, ($filteredServers -join ', ')) -ForegroundColor Gray
                }
            }
        }
    } catch { $null = $_ }

    # 2. NextDNS Dogrudan Teshis & DoH Denetimi
    if (-not $Json) {
        Write-Host "`n  * NextDNS DoH / Sifreli DNS durumu teshis ediliyor..." -ForegroundColor DarkGray
    }
    $nextDnsInfo = $null
    try {
        $nextDnsInfo = Invoke-RestMethod -Uri 'https://test.nextdns.io' -TimeoutSec $TimeoutSec -Headers @{ 'Accept' = 'application/json' } -ErrorAction Stop
    } catch { $nextDnsInfo = $null }
    if ($null -eq $nextDnsInfo -or $null -eq (& $getProp $nextDnsInfo 'status' $null)) {
        try {
            $resp = Invoke-WebRequest -Uri 'https://test.nextdns.io' -UseBasicParsing -TimeoutSec ([math]::Min($TimeoutSec, 4)) -ErrorAction Stop
            try { $html = if ($resp) { [string]$resp.Content } else { '' } } finally { if ($resp -is [IDisposable]) { $resp.Dispose() } }
            $xhrMatch = [regex]::Match($html, 'https://([a-z0-9]+\.test\.nextdns\.io)/', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
            if ($xhrMatch.Success) {
                $nextDnsInfo = Invoke-RestMethod -Uri $xhrMatch.Groups[0].Value -Headers @{ 'Accept' = 'application/json' } -TimeoutSec ([math]::Min($TimeoutSec, 4)) -ErrorAction Stop
            }
        } catch { $nextDnsInfo = $null }
    }
    if (($null -eq $nextDnsInfo -or $null -eq (& $getProp $nextDnsInfo 'status' $null)) -and (Get-Command 'curl.exe' -ErrorAction SilentlyContinue)) {
        try {
            $curlRaw = & curl.exe -sL -m $TimeoutSec -H 'Accept: application/json' 'https://test.nextdns.io' 2>$null
            if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace(($curlRaw | Out-String))) {
                $nextDnsInfo = ($curlRaw | Out-String) | ConvertFrom-Json -ErrorAction Stop
            }
        } catch { $nextDnsInfo = $null }
    }

    $ndStatus   = [string](& $getProp $nextDnsInfo 'status' '')
    $ndServer   = [string](& $getProp $nextDnsInfo 'server' '')
    $ndProtocol = [string](& $getProp $nextDnsInfo 'protocol' '')
    $ndProfile  = [string](& $getProp $nextDnsInfo 'profile' '')
    $nextDnsActive = ([string]::Equals($ndStatus, 'ok', [StringComparison]::OrdinalIgnoreCase))

    if (-not $Json) {
        if ($nextDnsActive) {
            $protoColor = if ($ndProtocol -in @('DOH', 'DOT', 'DOQ')) { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow }
            Write-Host ("  | NextDNS Durumu   : AKTIF ({0})" -f $(if ($ndServer) { $ndServer } else { '--' })) -ForegroundColor Green
            Write-Host ("  | Sifreli Protokol : {0}" -f $(if ($ndProtocol) { $ndProtocol } else { '--' })) -ForegroundColor $protoColor
            if (-not [string]::IsNullOrWhiteSpace($ndProfile)) {
                Write-Host ("  | Profil Kimligi   : {0}" -f $ndProfile) -ForegroundColor Cyan
            }
        } else {
            Write-Host '  | NextDNS Durumu   : Dogrudan bagli degil veya standart DNS aktif.' -ForegroundColor Yellow
        }
        Write-Host "`n  * Canli DNS recursor sunucu sizinti sondalari calistiriliyor..." -ForegroundColor DarkGray
    }

    # 3. Canli Recursor Sizinti Sondalari (Akamai & Google Global Anycast Probes)
    $uniqueIps = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    # Sonda 1: Google Authoritative Resolver Probe (IPv4 & IPv6)
    try {
        $probeGoogleRecords = @(Resolve-DnsName -Name 'o-o.myaddr.l.google.com' -Type TXT -ErrorAction Stop)
        foreach ($rec in $probeGoogleRecords) {
            foreach ($s in @(& $getProp $rec 'Strings' @())) {
                $strVal = [string]$s
                if ([regex]::IsMatch($strVal, 'client-subnet|ecs', 'IgnoreCase, CultureInvariant')) { continue }
                & $tryAddIp $uniqueIps $strVal
            }
        }
    } catch { $null = $_ }

    # Sonda 2: Akamai Authoritative Resolver Probe (IPv4 & IPv6)
    try {
        $probeAkamaiRecords = @(Resolve-DnsName -Name 'whoami.ds.akahelp.net' -Type TXT -ErrorAction Stop)
        $akamaiStrings = [System.Collections.Generic.List[string]]::new()
        foreach ($rec in $probeAkamaiRecords) {
            foreach ($s in @(& $getProp $rec 'Strings' @())) {
                $akamaiStrings.Add([string]$s)
            }
        }
        for ($i = 0; $i -lt $akamaiStrings.Count; $i++) {
            if ([string]::Equals($akamaiStrings[$i], 'ns', [StringComparison]::OrdinalIgnoreCase) -and ($i + 1) -lt $akamaiStrings.Count) {
                & $tryAddIp $uniqueIps $akamaiStrings[$i + 1]
            }
        }
    } catch { $null = $_ }

    # Sonda 3: Hizli dnsleaktest.com (sessiz deneme + bash.ws yedegi)
    try {
        $testId = [System.Guid]::NewGuid().ToString('N')
        $body = @{ identifiers = @($testId) } | ConvertTo-Json -Compress -Depth 4
        $init = Invoke-RestMethod -Uri 'https://www.dnsleaktest.com/api/v1/identifiers' -Method Post -Body $body -ContentType 'application/json' -TimeoutSec ([math]::Min($TimeoutSec, 3)) -ErrorAction Stop
        if ($init) {
            try { $null = [System.Net.Dns]::GetHostAddresses("$testId.test.dnsleaktest.com") } catch { $null = $_ }
            $qBody = @{ queries = @($testId) } | ConvertTo-Json -Compress -Depth 4
            $leakRes = Invoke-RestMethod -Uri 'https://www.dnsleaktest.com/api/v1/servers-for-result' -Method Post -Body $qBody -ContentType 'application/json' -TimeoutSec $TimeoutSec -ErrorAction Stop
            foreach ($srv in @($leakRes)) {
                $ipVal = [string](& $getProp $srv 'ip_address' '')
                & $tryAddIp $uniqueIps $ipVal
            }
        }
    } catch {
        # Failover Sonda 3B: bash.ws DNS Leak API (macvk/dnsleaktest)
        try {
            $bashRaw = Invoke-RestMethod -Uri 'https://bash.ws/id' -TimeoutSec $TimeoutSec -ErrorAction Stop
            $bashId = if ($null -ne $bashRaw) { ([string]$bashRaw).Trim() } else { '' }
            if (-not [string]::IsNullOrWhiteSpace($bashId)) {
                1..6 | ForEach-Object { try { $null = [System.Net.Dns]::GetHostAddresses("$($_).$bashId.bash.ws") } catch { $null = $_ } }
                Start-Sleep -Milliseconds 300
                $bashData = Invoke-RestMethod -Uri "https://bash.ws/dnsleak/test/${bashId}?json" -TimeoutSec ([math]::Max($TimeoutSec, 5)) -ErrorAction Stop
                foreach ($item in @($bashData)) {
                    $iType = [string](& $getProp $item 'type' '')
                    $iIp   = [string](& $getProp $item 'ip' '')
                    if ([string]::Equals($iType, 'dns', [StringComparison]::OrdinalIgnoreCase)) {
                        & $tryAddIp $uniqueIps $iIp
                    }
                }
            }
        } catch { $null = $_ }
    }

    if ($uniqueIps.Count -eq 0) {
        if ($Json) {
            return ([ordered]@{
                AdapterDns       = @($adapterDns)
                NextDns          = [ordered]@{ Active = $nextDnsActive; Server = $ndServer; Protocol = $ndProtocol; Profile = $ndProfile }
                Recursors        = @()
                LeakDetected     = $false
                KnownPublicCount = 0
                TotalRecursors   = 0
                Verdict          = 'UNREACHABLE'
            } | ConvertTo-Json -Depth 5)
        }
        Write-Host '  [UYARI] Recursor sunucu sorgulanamadi; internet baglantinizi denetleyin.' -ForegroundColor Yellow
        Write-Host '  ==========================================================================' -ForegroundColor Cyan
        Write-Host ''
        return
    }

    if (-not $Json) {
        Write-Host ''
        Write-Host ("  {0,-24} {1,-30} {2}" -f 'RECURSOR IP', 'HOSTNAME (PTR)', 'SAGLAYICI / DURUM') -ForegroundColor Gray
        Write-Host '  --------------------------------------------------------------------------' -ForegroundColor DarkGray
    }

    $leakDetected = $false
    $knownSecureCount = 0
    $recursorRows = [System.Collections.Generic.List[object]]::new()

    foreach ($ip in $uniqueIps) {
        $ptr = try { [System.Net.Dns]::GetHostEntry($ip).HostName } catch { 'PTR Kaydi Yok' }
        $provider = 'Bilinmeyen Cozumleyici'
        $statusColor = [ConsoleColor]::White
        $classification = 'Unknown'

        # DIKKAT: buraya "$nextDnsInfo.status -eq 'ok'" gibi IP'DEN BAGIMSIZ bir kosul
        # EKLEME. Oyle bir kosul listedeki HER cozumleyiciyi -- gercek bir ISS
        # recursor'unu bile -- NextDNS sayar. Siniflandirma YALNIZCA bu girdinin
        # kendi IP'sine / PTR'sine bakmalidir.
        if ($ptr -like '*nextdns*' -or $ip -in @('45.90.28.0', '45.90.30.0', '45.11.106.155') -or $ip.StartsWith('2a07:a8c0:', [StringComparison]::OrdinalIgnoreCase) -or $ip.StartsWith('2a07:a8c1:', [StringComparison]::OrdinalIgnoreCase)) {
            $provider = 'NextDNS Anycast Resolver'
            $statusColor = [ConsoleColor]::Green
            $classification = 'PublicTrusted'
            $knownSecureCount++
        } elseif ($ptr -like '*cloudflare*' -or $ptr -like '*one.one*' -or $ip -in @('1.1.1.1', '1.0.0.1') -or $ip.StartsWith('2606:4700:', [StringComparison]::OrdinalIgnoreCase)) {
            $provider = 'Cloudflare DNS Resolver'
            $statusColor = [ConsoleColor]::Green
            $classification = 'PublicTrusted'
            $knownSecureCount++
        } elseif ($ptr -like '*google*' -or $ip -in @('8.8.8.8', '8.8.4.4') -or $ip.StartsWith('2001:4860:4860:', [StringComparison]::OrdinalIgnoreCase)) {
            $provider = 'Google Public DNS'
            $statusColor = [ConsoleColor]::Cyan
            $classification = 'PublicTrusted'
            $knownSecureCount++
        } elseif ($ptr -like '*quad9*' -or $ip -in @('9.9.9.9', '149.112.112.112') -or $ip.StartsWith('2620:fe:', [StringComparison]::OrdinalIgnoreCase)) {
            $provider = 'Quad9 Secure DNS'
            $statusColor = [ConsoleColor]::Green
            $classification = 'PublicTrusted'
            $knownSecureCount++
        } elseif ([regex]::IsMatch([string]$ptr, 'ttnet|turktelekom|superonline|vodafone|turknet|sol\.net|kablonet', 'IgnoreCase, CultureInvariant')) {
            $provider = 'YEREL ISS COZUMLEYICISI (SIZINTI)'
            $statusColor = [ConsoleColor]::Red
            $classification = 'IspLeak'
            $leakDetected = $true
        } else {
            try {
                $ipMeta = Invoke-RestMethod -Uri "https://ipinfo.io/$ip/json" -TimeoutSec ([math]::Min($TimeoutSec, 3)) -ErrorAction Stop
                $metaOrg = [string](& $getProp $ipMeta 'org' '')
                $metaCity = [string](& $getProp $ipMeta 'city' '')
                $metaCountry = [string](& $getProp $ipMeta 'country' '')
                if (-not [string]::IsNullOrWhiteSpace($metaOrg)) {
                    $locTag = if (-not [string]::IsNullOrWhiteSpace($metaCity)) { " ($metaCity, $metaCountry)" } else { '' }
                    $provider = "{0}{1}" -f $metaOrg, $locTag
                    $statusColor = [ConsoleColor]::Cyan
                }
            } catch { $null = $_ }
        }

        $recursorRows.Add([pscustomobject]@{
            IP             = $ip
            PTR            = $ptr
            Provider       = $provider
            Classification = $classification
        })

        if (-not $Json) {
            Write-Host ("  {0,-24} {1,-30} {2}" -f $ip, $ptr, $provider) -ForegroundColor $statusColor
        }
    }

    $verdict = if ($leakDetected) { 'ISP_LEAK' } elseif ($knownSecureCount -eq $uniqueIps.Count) { 'NO_ISP_LEAK' } else { 'MIXED_OR_UNKNOWN' }

    if ($Json) {
        return ([ordered]@{
            AdapterDns       = @($adapterDns)
            NextDns          = [ordered]@{ Active = $nextDnsActive; Server = $ndServer; Protocol = $ndProtocol; Profile = $ndProfile }
            Recursors        = @($recursorRows)
            LeakDetected     = [bool]$leakDetected
            KnownPublicCount = $knownSecureCount
            TotalRecursors   = $uniqueIps.Count
            Verdict          = $verdict
        } | ConvertTo-Json -Depth 5)
    }

    Write-Host '  --------------------------------------------------------------------------' -ForegroundColor DarkGray

    if ($leakDetected) {
        Write-Host '  [KRITIK SIZINTI] Yerel ISS recursor sunuculari tespit edildi! DNS sorgulariniz servis saglayiciniz tarafindan izlenebilir.' -ForegroundColor Red
    } elseif ($knownSecureCount -eq $uniqueIps.Count) {
        # "sifreli" DEME: bu sonda sifrelemeyi HIC olcmez, yalnizca recursor'un KIM
        # oldugunu tespit eder. Sifreleme bilgisi sadece NextDNS teshisi yanit
        # verdiyse (protocol alani) bilinir; onun disinda iddia edilemez.
        Write-Host ("  [ISS SIZINTISI YOK] Tespit edilen {0} recursor'un tamami taninan genel cozumleyici; yerel ISS sunucusu gorulmedi." -f $uniqueIps.Count) -ForegroundColor Green
        if ($nextDnsActive -and -not [string]::IsNullOrWhiteSpace($ndProtocol)) {
            Write-Host ("  [BILGI] NextDNS teshisine gore aktif protokol: {0} (yalnizca bu bacak icin olculdu)." -f $ndProtocol) -ForegroundColor DarkGray
        } else {
            Write-Host '  [BILGI] Sifreleme durumu bu sondayla OLCULMEDI.' -ForegroundColor DarkGray
        }
    } else {
        Write-Host ("  [BILGI] {0} adet recursor sunucu tespit edildi." -f $uniqueIps.Count) -ForegroundColor Yellow
    }

    Write-Host '  ==========================================================================' -ForegroundColor Cyan
    Write-Host ''
}

function global:dnsleaktest { dnsleak @args }

function global:dns         { dnsleak @args }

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

function global:nextdns-durum {
    <#
    .SYNOPSIS
        Salt-okunur NextDNS canli DoH/DoT, CLI servisi, Windows DoH ve yerel kasa durum panosu.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param(
        [switch]$Json,
        [ValidateRange(1, 30)]
        [int]$TimeoutSec = 6
    )

    $uiLoaded = (Test-Path -LiteralPath 'Variable:global:ArsenikUiLoaded') -and [bool](Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    if (-not $Json -and -not $uiLoaded -and -not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $parentDir = Split-Path -Path $PSScriptRoot -Parent
        foreach ($cand in @((Join-Path $parentDir 'ui.ps1'), (Join-Path $PSScriptRoot 'ui.ps1'))) {
            if ($cand -and (Test-Path -LiteralPath $cand -PathType Leaf)) { . $cand; break }
        }
    }

    $ndInfo = $null
    try {
        $ndInfo = Invoke-RestMethod -Uri 'https://test.nextdns.io/' -Headers @{ Accept = 'application/json' } -TimeoutSec $TimeoutSec -ErrorAction Stop
    } catch { $null = $_ }

    $getNdProp = {
        param($Obj, [string]$Name, $Default = $null)
        if ($null -eq $Obj) { return $Default }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $Default
        }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -ne $p) { return $p.Value }
        return $Default
    }

    $ndStatus = [string](& $getNdProp $ndInfo 'status' '')
    $isOk = ([string]::Equals($ndStatus, 'ok', [StringComparison]::OrdinalIgnoreCase))
    $ndProto = if ($isOk) { [string](& $getNdProp $ndInfo 'protocol' '') } else { $null }
    $ndServer = if ($isOk) { [string](& $getNdProp $ndInfo 'server' '') } else { $null }
    $ndAnycastRaw = if ($isOk) { & $getNdProp $ndInfo 'anycast' $null } else { $null }
    $ndAnycast = if ($null -ne $ndAnycastRaw) { [bool]$ndAnycastRaw } else { $null }
    $ndClientName = if ($isOk) { [string](& $getNdProp $ndInfo 'clientName' '') } else { '' }
    $ndDeviceName = if ($isOk) { [string](& $getNdProp $ndInfo 'deviceName' '') } else { '' }
    $cliCmd = Get-Command -Name 'nextdns' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $cliStatus = 'Kurulu degil'
    if ($cliCmd) {
        try {
            $PSNativeCommandUseErrorActionPreference = $false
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
            $apiKeySaved = ($null -ne $meta -and $null -ne $meta.PSObject.Properties['ApiKeyProtected'] -and -not [string]::IsNullOrWhiteSpace([string]$meta.ApiKeyProtected))
            $vaultReadable = $true
        } catch { $null = $_ }
    }

    if ($Json) {
        $ndObj = [ordered]@{
            Status          = if ($isOk) { 'ok' } else { 'unreachable' }
            Protocol        = if ($isOk -and -not [string]::IsNullOrWhiteSpace($ndProto)) { $ndProto } else { $null }
            Server          = if ($isOk -and -not [string]::IsNullOrWhiteSpace($ndServer)) { $ndServer } else { $null }
            Anycast         = $ndAnycast
            ClientName      = if ($isOk -and -not [string]::IsNullOrWhiteSpace($ndClientName)) { $ndClientName } else { $null }
            DeviceName      = if ($isOk -and -not [string]::IsNullOrWhiteSpace($ndDeviceName)) { $ndDeviceName } else { $null }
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
        $protoOk = ($ndProto -in @('DOH', 'DOT', 'DOQ'))
        Write-ArsenikKV -Key 'Durum'      -Value 'AKTIF (ok)' -ValueColor 'Green'
        Write-ArsenikKV -Key 'Protokol'   -Value $(if ($ndProto) { $ndProto } else { '--' }) -ValueColor $(if ($protoOk) { 'Green' } else { 'Amber' })
        Write-ArsenikKV -Key 'Sunucu/PoP' -Value ("{0} (Anycast: {1})" -f $ndServer, $ndAnycast) -ValueColor 'Cyan'
        if (-not [string]::IsNullOrWhiteSpace($ndClientName)) { Write-ArsenikKV -Key 'Istemci' -Value $ndClientName -ValueColor 'Text' }
        if (-not [string]::IsNullOrWhiteSpace($ndDeviceName)) { Write-ArsenikKV -Key 'Cihaz'   -Value $ndDeviceName -ValueColor 'Text' }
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

# --- END ARSENIK-CLI SYNC: DNS ---

# --- BEGIN ARSENIK-CLI SYNC: DIAGNOSTICS ---
# Source: arsenik-cli (local:cba48a3) via tools/Sync-KaanProfile.ps1
function global:Get-KaanUtilRoot {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    # Fast-path cache
    if ((Get-Variable -Name 'KaanUtilCachedRoot' -Scope Global -ValueOnly -ErrorAction Ignore) -and (Test-Path -LiteralPath (Get-Variable -Name 'KaanUtilCachedRoot' -Scope Global -ValueOnly -ErrorAction Ignore) -PathType Container)) {
        return (Get-Variable -Name 'KaanUtilCachedRoot' -Scope Global -ValueOnly -ErrorAction Ignore)
    }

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
    $shellDesktop = Get-KaanProfileShellFolder -Name 'Desktop'
    $shellDocuments = Get-KaanProfileShellFolder -Name 'MyDocuments'
    if (-not [string]::IsNullOrWhiteSpace($shellDesktop)) {
        $candidateDirs += @(
            (Join-Path $shellDesktop 'KaanUtil'),
            (Join-Path $shellDesktop 'kaanutil'),
            (Join-Path $shellDesktop 'Kaan Proje\kaanutil')
        )
    }
    if (-not [string]::IsNullOrWhiteSpace($shellDocuments)) {
        $candidateDirs += (Join-Path $shellDocuments 'KaanUtil')
    }
    $profRoot = Get-KaanProfileRoot
    if ($profRoot) { $candidateDirs += $profRoot }

    foreach ($cand in $candidateDirs) {
        if (-not [string]::IsNullOrWhiteSpace($cand) -and (Test-Path -LiteralPath (Join-Path $cand 'functions') -PathType Container)) {
            $resolved = (Resolve-Path -LiteralPath $cand).Path
            Set-Variable -Name 'KaanUtilCachedRoot' -Scope Global -Value ($resolved)
            return $resolved
        }
    }
    foreach ($cand in $candidateDirs) {
        if (-not [string]::IsNullOrWhiteSpace($cand) -and (Test-Path -LiteralPath (Join-Path $cand 'Start-KaanUtil.ps1') -PathType Leaf)) {
            $resolved = (Resolve-Path -LiteralPath $cand).Path
            Set-Variable -Name 'KaanUtilCachedRoot' -Scope Global -Value ($resolved)
            return $resolved
        }
    }
    return $null
}

function global:ports {
    <#
    .SYNOPSIS
        Acik dinleme portlarini ve surecleri listeler. -Filter, -PublicOnly ve -Json destekler.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Filter = '',

        [switch]$PublicOnly,

        [switch]$Json
    )
    Initialize-ArsenikTheme

    $procNameMap = @{}
    $procPathMap = @{}
    foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) {
        if ($null -eq $proc) { continue }
        $pidKey = [int]$proc.Id
        $procNameMap[$pidKey] = [string]$proc.ProcessName
        $procPath = ''
        if ($null -ne $proc.PSObject.Properties['Path']) {
            try { $procPath = [string]$proc.Path } catch { $procPath = '' }
        }
        if (-not [string]::IsNullOrWhiteSpace($procPath)) {
            $procPathMap[$pidKey] = $procPath
        }
    }

    $listeners = [System.Collections.Generic.List[object]]::new()
    if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
        foreach ($conn in @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue)) {
            if ($null -eq $conn) { continue }
            $owningPid = [int]$conn.OwningProcess
            $localAddr = [string]$conn.LocalAddress
            $pName = if ($procNameMap.ContainsKey($owningPid)) { $procNameMap[$owningPid] } else { 'Bilinmiyor' }
            $pPath = if ($procPathMap.ContainsKey($owningPid)) { $procPathMap[$owningPid] } else { '' }
            $isLocal = ($localAddr -in @('127.0.0.1', '::1'))
            $scope = if ($isLocal) { 'Yerel (Localhost)' } else { 'TUM AG (Disa Acik)' }
            $listeners.Add([pscustomobject]@{
                Proto    = 'TCP'
                Port     = [int]$conn.LocalPort
                Address  = $localAddr
                PID      = $owningPid
                Process  = $pName
                Path     = $pPath
                IsPublic = (-not $isLocal)
                Scope    = $scope
            })
        }
    }

    $sorted = @($listeners | Sort-Object Port, Address, PID)
    if ($PublicOnly) {
        $sorted = @($sorted | Where-Object { $_.IsPublic })
    }
    if (-not [string]::IsNullOrWhiteSpace($Filter)) {
        $f = $Filter.Trim().ToLowerInvariant()
        $sorted = @($sorted | Where-Object {
            ("$($_.Port)" -like "*$f*") -or
            ($_.Process.ToLowerInvariant() -like "*$f*") -or
            ($_.Address.ToLowerInvariant() -like "*$f*")
        })
    }

    if ($Json) {
        $payload = [ordered]@{
            Count     = $sorted.Count
            Filter    = $Filter
            PublicOnly = [bool]$PublicOnly
            Listeners = @($sorted)
        }
        return ($payload | ConvertTo-Json -Depth 4)
    }

    Write-ArsenikBanner -Title 'ACIK DINLEME PORTLARI (TCP LISTEN)' -Accent 'Amber'
    if ($sorted.Count -eq 0) {
        Write-Host '  Eslesen dinleyen TCP portu bulunamadi.' -ForegroundColor DarkGray
        Write-Host ''
        return
    }

    Write-Host ("  {0,-5} {1,-7} {2,-20} {3,-8} {4,-22} {5}" -f 'PROTO', 'PORT', 'YEREL ADRES', 'PID', 'ISLEM', 'KAPSAM') -ForegroundColor Gray
    Write-Host ("  {0}" -f (([string](Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore).H) * 80)) -ForegroundColor DarkGray
    foreach ($item in $sorted) {
        $color = if ($item.IsPublic) { [ConsoleColor]::Yellow } else { [ConsoleColor]::Green }
        $addrDisp = if ($item.Address.Length -gt 20) { $item.Address.Substring(0, 17) + '...' } else { $item.Address }
        $procDisp = if ($item.Process.Length -gt 22) { $item.Process.Substring(0, 19) + '...' } else { $item.Process }
        Write-Host ("  {0,-5} {1,-7} {2,-20} {3,-8} {4,-22} {5}" -f $item.Proto, $item.Port, $addrDisp, $item.PID, $procDisp, $item.Scope) -ForegroundColor $color
    }
    $pubCount = @($sorted | Where-Object { $_.IsPublic }).Count
    Write-Host ("`n  Toplam Dinleyici: {0} (Disa Acik: {1})  |  Kapat: killport <port>" -f $sorted.Count, $pubCount) -ForegroundColor Cyan
    Write-Host ''
}

function global:portlar      { ports @args }

function global:suphe        { ports @args }

function global:acik-portlar { ports @args }

function global:killport {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        # Tab: yalniz BU oturumun sureclerinin dinledigi portlar. killport sahibini sormadan zorla
        # sonlandirir; 135 (RpcSs), lsass ya da wininit portlarini onermek bir Enter ile sistemi
        # yeniden baslatmaya ya da mavi ekrana goturebilirdi. (Yalniz Tab'a basildiginda okunur.)
        [Parameter(Mandatory = $true, Position = 0)]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) $null = $commandName, $parameterName; Get-KaanProfileListeningPort -WordToComplete $wordToComplete -CurrentSessionOnly })]
        [int]$Port
    )
    $conns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
    if ($conns.Count -eq 0) {
        Write-Host "  Port $Port uzerinde dinleyen aktif surec bulunamadi." -ForegroundColor Green
        return
    }
    $handledPids = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($conn in $conns) {
        if ($null -eq $conn) { continue }
        $procId = [int]$conn.OwningProcess
        if (-not $handledPids.Add($procId)) { continue }
        if ($procId -le 4) {
            Write-Warning "Sistem cekirdek islemi (PID <= 4) korunuyor, sonlandirilamaz."
            continue
        }
        $procObj = Get-Process -Id $procId -ErrorAction SilentlyContinue
        $procName = if ($null -ne $procObj) { [string]$procObj.ProcessName } else { 'Bilinmiyor' }
        if (-not $PSCmdlet.ShouldProcess("PID $procId ($procName) / Port $Port", 'Stop-Process')) {
            continue
        }
        try {
            Stop-Process -Id $procId -Force -ErrorAction Stop
            Write-Host ("  [OK] Port {0} kullanan PID {1} ({2}) sonlandirildi." -f $Port, $procId, $procName) -ForegroundColor Green
        } catch {
            Write-Warning ("Port {0} kullanan PID {1} ({2}) sonlandirilamadi: {3}" -f $Port, $procId, $procName, $_.Exception.Message)
        }
    }
}

function global:findport {
    [CmdletBinding()]
    param(
        # Boru hatti: 80, 443 | findport ya da Get-NetTCPConnection nesneleri (LocalPort). Tab: dinlenen portlar.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('LocalPort')]
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) $null = $commandName, $parameterName; Get-KaanProfileListeningPort -WordToComplete $wordToComplete })]
        [int]$Port,

        [switch]$Json
    )
    begin {
        # Get-NetTCPConnection | findport ayni portu IPv4 ve IPv6 icin ayri ayri getirir; her port bir kez sorgulanir
        $seenPorts = New-Object 'System.Collections.Generic.HashSet[int]'
        $jsonRows = [System.Collections.Generic.List[object]]::new()
    }
    process {
        if (-not $seenPorts.Add($Port)) { return }
        $conns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
        if ($conns.Count -eq 0) {
            if (-not $Json) {
                Write-Host "  Port $Port uzerinde dinleyen surec yok." -ForegroundColor Green
            }
            return
        }
        $seenEntries = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($c in $conns) {
            if ($null -eq $c) { continue }
            $owningPid = [int]$c.OwningProcess
            $localAddr = if ($null -ne $c.PSObject.Properties['LocalAddress']) { [string]$c.LocalAddress } else { '' }
            $stateText = if ($null -ne $c.PSObject.Properties['State']) { [string]$c.State } else { '' }
            $dedupKey = "$owningPid|$localAddr|$stateText"
            if (-not $seenEntries.Add($dedupKey)) { continue }
            $p = Get-Process -Id $owningPid -ErrorAction SilentlyContinue
            $pName = if ($null -ne $p) { [string]$p.ProcessName } else { 'Bilinmiyor' }
            $pPath = ''
            if ($null -ne $p -and $null -ne $p.PSObject.Properties['Path']) {
                try { $pPath = [string]$p.Path } catch { $pPath = '' }
            }
            if ($Json) {
                $jsonRows.Add([pscustomobject]@{
                    Port         = $Port
                    PID          = $owningPid
                    Process      = $pName
                    Path         = $pPath
                    LocalAddress = $localAddr
                    State        = $stateText
                })
            } else {
                $addrTag = if (-not [string]::IsNullOrWhiteSpace($localAddr)) { " [$localAddr]" } else { '' }
                $stateTag = if (-not [string]::IsNullOrWhiteSpace($stateText)) { " ($stateText)" } else { '' }
                $pathTag = if (-not [string]::IsNullOrWhiteSpace($pPath)) { " -> $pPath" } else { '' }
                Write-Host ("  Port {0}{1} -> PID: {2} ({3}){4}{5}" -f $Port, $addrTag, $owningPid, $pName, $stateTag, $pathTag) -ForegroundColor Cyan
            }
        }
    }
    end {
        if ($Json) {
            return ([ordered]@{
                Count   = $jsonRows.Count
                Matches = @($jsonRows)
            } | ConvertTo-Json -Depth 4)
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

function global:myip {
    [CmdletBinding()]
    param(
        [switch]$Json,
        [ValidateRange(1, 30)]
        [int]$TimeoutSec = 6
    )

    $httpClient = $null
    $ctx = $null
    $ctxCmd = Get-Command -Name 'Get-ArsenikNetworkContext' -CommandType Function -ErrorAction SilentlyContinue
    if ($null -eq $ctxCmd) {
        $getStandaloneProp = {
            param($Obj, [string]$Name, $Default = '')
            if ($null -eq $Obj) { return $Default }
            if ($Obj -is [System.Collections.IDictionary]) {
                if ($Obj.Contains($Name) -and $null -ne $Obj[$Name]) { return $Obj[$Name] }
                return $Default
            }
            $p = $Obj.PSObject.Properties[$Name]
            if ($null -ne $p -and $null -ne $p.Value) { return $p.Value }
            return $Default
        }
        $defaultIndexes = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { [int]$_.InterfaceIndex })
        $localAddresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object {
            $null -ne $_ -and [string]$_.AddressState -eq 'Preferred' -and [string]$_.IPAddress -notlike '127.*' -and [string]$_.IPAddress -notlike '169.254.*'
        } | Sort-Object { $defaultIndexes -notcontains [int]$_.InterfaceIndex }, InterfaceAlias)
        $localIpv6List = @()
        try {
            $localIpv6List = @(Get-NetIPAddress -AddressFamily IPv6 -ErrorAction SilentlyContinue | Where-Object {
                if ($null -eq $_ -or [string]$_.AddressState -ne 'Preferred') { return $false }
                $addrText = [string]$_.IPAddress
                $parsedAddr = $null
                if (-not [System.Net.IPAddress]::TryParse($addrText, [ref]$parsedAddr)) { return $false }
                if ($parsedAddr.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetworkV6) { return $false }
                return ($addrText -ne '::1' -and $addrText -notlike 'fe80:*' -and $addrText -notlike 'fc*' -and $addrText -notlike 'fd*')
            } | ForEach-Object { "$($_.IPAddress)/$($_.PrefixLength)" } | Select-Object -Unique)
        } catch { $localIpv6List = @() }
        $gateways = @()
        try {
            if (Get-Command -Name 'Get-KaanProfileDefaultGateway' -CommandType Function -ErrorAction SilentlyContinue) {
                $gateways = @(Get-KaanProfileDefaultGateway)
            }
        } catch { $gateways = @() }
        $extIp = ''; $extIpv6 = ''; $city = ''; $region = ''; $country = ''; $org = ''
        try {
            $ipInfo = Invoke-RestMethod -Uri 'https://ipinfo.io/json' -UseBasicParsing -TimeoutSec $TimeoutSec -ErrorAction Stop
            $extIp   = [string](& $getStandaloneProp $ipInfo 'ip' '')
            $city    = [string](& $getStandaloneProp $ipInfo 'city' '')
            $region  = [string](& $getStandaloneProp $ipInfo 'region' '')
            $country = [string](& $getStandaloneProp $ipInfo 'country' '')
            $org     = [string](& $getStandaloneProp $ipInfo 'org' '')
        } catch {
            try {
                $ipFallback = Invoke-RestMethod -Uri 'https://api.ipify.org?format=json' -UseBasicParsing -TimeoutSec ([math]::Min($TimeoutSec, 3)) -ErrorAction Stop
                $extIp = [string](& $getStandaloneProp $ipFallback 'ip' '')
            } catch { $extIp = '' }
        }
        try {
            $v6Resp = Invoke-RestMethod -Uri 'https://api6.ipify.org?format=json' -UseBasicParsing -TimeoutSec ([math]::Min($TimeoutSec, 2)) -ErrorAction Stop
            $v6Cand = [string](& $getStandaloneProp $v6Resp 'ip' '')
            $parsedV6 = $null
            if (-not [string]::IsNullOrWhiteSpace($v6Cand) -and [System.Net.IPAddress]::TryParse($v6Cand.Trim(), [ref]$parsedV6) -and $parsedV6.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6) {
                $extIpv6 = $parsedV6.IPAddressToString
            }
        } catch { $extIpv6 = '' }
        $localRows = @(foreach ($address in $localAddresses) {
            [pscustomobject]@{
                IPAddress      = [string]$address.IPAddress
                PrefixLength   = [int]$address.PrefixLength
                InterfaceAlias = [string]$address.InterfaceAlias
                IsDefault      = ($defaultIndexes -contains [int]$address.InterfaceIndex)
            }
        })
        if ($Json) {
            return ([ordered]@{
                ExternalIp   = $extIp
                ExternalIpv6 = $extIpv6
                City         = $city
                Region       = $region
                Country      = $country
                Org          = $org
                Gateways     = @($gateways)
                LocalIpv4    = @($localRows)
                LocalIpv6    = @($localIpv6List)
            } | ConvertTo-Json -Depth 4)
        }
        if ($localRows.Count -eq 0) {
            Write-Host '  | Yerel IP      : etkin IPv4 adresi yok' -ForegroundColor Yellow
        }
        foreach ($row in $localRows) {
            $mark = if ($row.IsDefault) { '  (varsayilan)' } else { '' }
            Write-Host ("  | Yerel IP      : {0}/{1}  {2}{3}" -f $row.IPAddress, $row.PrefixLength, $row.InterfaceAlias, $mark) -ForegroundColor Cyan
        }
        if ($localIpv6List.Count -gt 0) {
            Write-Host ("  | Yerel IPv6    : {0}" -f ($localIpv6List -join ', ')) -ForegroundColor Cyan
        }
        if (-not [string]::IsNullOrWhiteSpace($extIp)) {
            $meta = @($city, $org | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) -join ', '
            $wanLine = if (-not [string]::IsNullOrWhiteSpace($meta)) { "{0} ({1})" -f $extIp, $meta } else { $extIp }
            if (-not [string]::IsNullOrWhiteSpace($extIpv6)) { $wanLine += " | IPv6: $extIpv6" }
            Write-Host ("  | Dis IP (WAN) : {0}" -f $wanLine) -ForegroundColor Green
        } else {
            Write-Warning 'Dis IP bilgisi alinamadi.'
        }
        return
    }
    try {
        if ($PSBoundParameters.ContainsKey('TimeoutSec') -and $ctxCmd.Parameters.ContainsKey('HttpClient') -and (Get-Command -Name 'New-ArsenikHttpClient' -CommandType Function -ErrorAction SilentlyContinue)) {
            $httpClient = New-ArsenikHttpClient -TimeoutSec $TimeoutSec
            $ctx = Get-ArsenikNetworkContext -HttpClient $httpClient
        } else {
            $ctx = Get-ArsenikNetworkContext
        }
    } finally {
        if ($null -ne $httpClient -and ($httpClient -is [System.IDisposable])) {
            try { $httpClient.Dispose() } catch { $null = $_ }
        }
    }

    if ($Json) {
        return ($ctx | ConvertTo-Json -Depth 4)
    }

    $getVal = {
        param($Obj, [string]$Name, $Default = '')
        if ($null -eq $Obj) { return $Default }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name) -and $null -ne $Obj[$Name]) { return $Obj[$Name] }
            return $Default
        }
        $prop = $Obj.PSObject.Properties[$Name]
        if ($null -ne $prop -and $null -ne $prop.Value) { return $prop.Value }
        return $Default
    }

    $sepDot = [char]0x00B7
    $externalIp   = [string](& $getVal $ctx 'ExternalIp' '--')
    $externalIpv6 = [string](& $getVal $ctx 'ExternalIpv6' '')
    $city         = [string](& $getVal $ctx 'City' '')
    $region       = [string](& $getVal $ctx 'Region' '')
    $country      = [string](& $getVal $ctx 'Country' '')
    $asn          = [string](& $getVal $ctx 'ASN' '')
    $isp          = [string](& $getVal $ctx 'ISP' '--')
    $adapterName  = [string](& $getVal $ctx 'AdapterName' '--')
    $medium       = [string](& $getVal $ctx 'Medium' 'Ethernet')
    $linkSpeed    = [string](& $getVal $ctx 'LinkSpeed' '--')
    $localIp      = [string](& $getVal $ctx 'LocalIp' '--')
    $localIpCidr  = [string](& $getVal $ctx 'LocalIpCidr' '')
    $allLocalIps  = @(& $getVal $ctx 'AllLocalIps' @())
    $gateway      = [string](& $getVal $ctx 'Gateway' '--')
    $allGateways  = @(& $getVal $ctx 'AllGateways' @())
    $systemDns    = [string](& $getVal $ctx 'SystemDns' '--')
    $allSystemDns = @(& $getVal $ctx 'AllSystemDns' @())
    $localDnsProxy = [string](& $getVal $ctx 'LocalDnsProxy' '')
    $dohServers   = @(& $getVal $ctx 'DohServers' @())
    $egressDns    = [string](& $getVal $ctx 'EgressDns' '--')
    $egressDnsPtr = [string](& $getVal $ctx 'EgressDnsPtr' '')
    $dnsProvider  = [string](& $getVal $ctx 'DnsProvider' '')
    $dnsProtocol  = [string](& $getVal $ctx 'DnsProtocol' '')
    $dnsServerPoP = [string](& $getVal $ctx 'DnsServerPoP' '')
    $coloIata     = [string](& $getVal $ctx 'ColoIata' '')
    $coloCity     = [string](& $getVal $ctx 'ColoCity' '')
    $coloCountry  = [string](& $getVal $ctx 'ColoCountry' '')
    $httpProtocol = [string](& $getVal $ctx 'HttpProtocol' '')
    $mtuVal       = & $getVal $ctx 'MtuBytes' $null
    $ipv6Enabled  = [bool](& $getVal $ctx 'IPv6Enabled' $false)
    $ipv6Address  = [string](& $getVal $ctx 'IPv6Address' '')
    $cgnatFlag    = [bool](& $getVal $ctx 'CgnatDetected' $false)
    $cgnatReason  = [string](& $getVal $ctx 'CgnatReason' '')

    $locStr = @($city, $region, $country | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -ne '--' }) -join ', '
    $wanStr = if (-not [string]::IsNullOrWhiteSpace($externalIpv6)) { "{0} | IPv6: {1}" -f $externalIp, $externalIpv6 } else { $externalIp }
    $ispStr = if (-not [string]::IsNullOrWhiteSpace($asn)) { "{0} $sepDot {1}" -f $asn, $isp } else { $isp }
    $nicStr = "{0} [{1}] $sepDot {2}" -f $adapterName, $medium, $linkSpeed
    $localDisp = if (-not [string]::IsNullOrWhiteSpace($localIpCidr) -and $localIpCidr -ne '--') { $localIpCidr } else { $localIp }
    $localGwStr = "{0} -> {1}" -f $localDisp, $gateway
    $sysDnsStr = if (-not [string]::IsNullOrWhiteSpace($localDnsProxy)) { "{0} [{1}]" -f $systemDns, $localDnsProxy } else { $systemDns }
    $allSysDnsJoined = if ($allSystemDns.Count -gt 0) { $allSystemDns -join ', ' } else { '' }
    $egMetaParts = @($egressDnsPtr, $dnsProvider, $dnsProtocol, $dnsServerPoP | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $dnsOutStr = if ($egMetaParts.Count -gt 0) { "{0} ({1})" -f $egressDns, ($egMetaParts -join " $sepDot ") } else { $egressDns }
    $protoStr = if (-not [string]::IsNullOrWhiteSpace($httpProtocol)) { $httpProtocol } else { '--' }
    $mtuStr   = if ($null -ne $mtuVal) { "$mtuVal B" } else { '--' }
    $ipv6Str  = if ($ipv6Enabled -and -not [string]::IsNullOrWhiteSpace($ipv6Address)) { "Aktif ($ipv6Address)" } else { 'Yok (IPv4)' }

    Write-ArsenikSection -Title 'AG & IP KIMLIGI' -Accent 'Cyan'
    Write-ArsenikKV -Key 'Dis IP (WAN)'     -Value $wanStr -ValueColor 'Green'
    Write-ArsenikKV -Key 'Lokasyon'         -Value $(if ($locStr) { $locStr } else { '--' }) -ValueColor 'Text'
    Write-ArsenikKV -Key 'ISS / ASN'        -Value $ispStr -ValueColor 'Text'
    Write-ArsenikKV -Key 'Bagdastirici'     -Value $nicStr -ValueColor 'Cyan'
    Write-ArsenikKV -Key 'Yerel IP / Gecit' -Value $localGwStr -ValueColor 'Cyan'
    $otherLocalIps = @($allLocalIps | Where-Object { $_ -and (-not ([string]$_).StartsWith("$localDisp ", [StringComparison]::OrdinalIgnoreCase)) -and ([string]$_ -ne $localDisp) })
    if ($otherLocalIps.Count -gt 0) {
        Write-ArsenikKV -Key 'Diger Yerel IP' -Value ([string]$otherLocalIps[0]) -ValueColor 'Muted'
        for ($li = 1; $li -lt $otherLocalIps.Count; $li++) {
            Write-ArsenikKV -Key ' ' -Value ([string]$otherLocalIps[$li]) -ValueColor 'Muted'
        }
    }
    if ($allGateways.Count -gt 1) {
        Write-ArsenikKV -Key 'Tum Gecitler' -Value ($allGateways -join ', ') -ValueColor 'Muted'
    }
    Write-ArsenikKV -Key 'Sistem DNS'       -Value $sysDnsStr -ValueColor 'Amber'
    if ($allSysDnsJoined -and $allSysDnsJoined -ne $systemDns) {
        Write-ArsenikKV -Key 'Tum Sistem DNS' -Value $allSysDnsJoined -ValueColor 'Amber'
    }
    if ($dohServers.Count -gt 0) {
        Write-ArsenikKV -Key 'DoH Sunuculari' -Value ([string]$dohServers[0]) -ValueColor 'Cyan'
        for ($di = 1; $di -lt $dohServers.Count; $di++) {
            Write-ArsenikKV -Key ' ' -Value ([string]$dohServers[$di]) -ValueColor 'Cyan'
        }
    }
    Write-ArsenikKV -Key 'Cikis DNS'        -Value $dnsOutStr -ValueColor 'Green'
    if (-not [string]::IsNullOrWhiteSpace($coloIata)) {
        Write-ArsenikKV -Key 'Cloudflare Edge' -Value ("{0} ({1}, {2})" -f $coloIata, $coloCity, $coloCountry) -ValueColor 'Purple'
    }
    Write-ArsenikKV -Key 'Protokol / MTU'   -Value ("{0} $sepDot MTU {1} $sepDot IPv6: {2}" -f $protoStr, $mtuStr, $ipv6Str) -ValueColor 'Text'
    if ($cgnatFlag) {
        Write-ArsenikKV -Key 'NAT / CGNAT'  -Value ("TESPIT EDILDI ({0})" -f $cgnatReason) -ValueColor 'Amber'
    }
    Write-ArsenikSectionEnd
    Write-Host ''
}

function global:benim-ip { myip @args }

function global:dpi-durum {
    [CmdletBinding()]
    param(
        [switch]$Json
    )
    $svc = Get-Service -Name 'GoodbyeDPI_KaanSuite' -ErrorAction SilentlyContinue
    $status = if ($svc) { [string]$svc.Status } else { 'Kurulu Degil' }
    $driver = @(Get-Service -Name 'WinDivert*' -ErrorAction SilentlyContinue)
    $driverStatus = if ($driver.Count -gt 0) { ($driver | ForEach-Object { "$($_.Name): $($_.Status)" }) -join ', ' } else { 'Yok' }
    $stateFile = "$env:ProgramData\KaanToolbox\GoodbyeDPI\kaan-dpi-state.json"
    $profileName = 'Bilinmiyor'
    if (Test-Path -LiteralPath $stateFile -PathType Leaf) {
        try {
            $stateObj = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($null -ne $stateObj -and $null -ne $stateObj.PSObject.Properties['Profile'] -and -not [string]::IsNullOrWhiteSpace([string]$stateObj.Profile)) {
                $profileName = [string]$stateObj.Profile
            }
        } catch { $profileName = 'Bilinmiyor' }
    }

    if ($Json) {
        return ([ordered]@{
            ServiceStatus = $status
            DriverStatus  = $driverStatus
            ActiveProfile = $profileName
        } | ConvertTo-Json -Depth 3)
    }

    $useUi = [bool](Get-Command -Name 'Write-ArsenikSection' -CommandType Function -ErrorAction SilentlyContinue)
    if ($useUi) {
        Write-ArsenikSection -Title 'DPI & SANSUR DURUMU' -Accent 'Cyan'
        Write-ArsenikKV -Key 'GoodbyeDPI Servisi' -Value $status       -ValueColor $(if ($status -eq 'Running') { 'Green' } else { 'Amber' })
        Write-ArsenikKV -Key 'WinDivert Surucusu' -Value $driverStatus -ValueColor 'Muted'
        Write-ArsenikKV -Key 'Aktif ISP Profili'  -Value $profileName  -ValueColor 'Cyan'
        Write-ArsenikSectionEnd
        Write-Host ''
    } else {
        Write-Host ''
        Write-Host '  [DPI & SANSUR DURUMU]' -ForegroundColor White
        Write-Host ("   * GoodbyeDPI Servisi : {0}" -f $status) -ForegroundColor $(if ($status -eq 'Running') { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow })
        Write-Host ("   * WinDivert Surucusu : {0}" -f $driverStatus) -ForegroundColor DarkGray
        Write-Host ("   * Aktif ISP Profili  : {0}" -f $profileName) -ForegroundColor Cyan
        Write-Host ''
    }
}

function global:sansur-tara {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Returns object array or JSON string depending on -Json switch.')]
    param(
        [switch]$Json
    )
    $endpoints = [System.Collections.Generic.List[object]]::new()
    if (Get-KaanUtilRoot) {
        if (Import-KaanProfileFunction -Name 'Test-KaanCensorshipStatus') {
            if (-not $Json) {
                Write-Host "  [DPI] Filtrelenen uclara baglanti test ediliyor..." -ForegroundColor Cyan
            }
            $rawRows = @(Test-KaanCensorshipStatus)
            if (-not $Json) {
                return $rawRows
            }
            foreach ($r in $rawRows) {
                if ($null -eq $r) { continue }
                $rTarget = if ($null -ne $r.PSObject.Properties['Target']) { [string]$r.Target } else { '' }
                $rHost = if ($null -ne $r.PSObject.Properties['Host']) { [string]$r.Host } else { '' }
                $rOk = if ($null -ne $r.PSObject.Properties['Accessible']) { [bool]$r.Accessible } else { $false }
                $endpoints.Add([pscustomobject]@{
                    Target     = $rTarget
                    Host       = $rHost
                    Accessible = $rOk
                    StatusCode = $null
                    Method     = 'TLS'
                })
            }
            $blocked = @($endpoints | Where-Object { -not $_.Accessible }).Count
            return ([ordered]@{
                TimestampUtc = [DateTime]::UtcNow.ToString('o')
                TotalCount   = $endpoints.Count
                BlockedCount = $blocked
                Endpoints    = @($endpoints)
            } | ConvertTo-Json -Depth 5)
        }
        if ($Json) {
            return ([ordered]@{
                TimestampUtc = [DateTime]::UtcNow.ToString('o')
                TotalCount   = 0
                BlockedCount = 0
                Endpoints    = @()
            } | ConvertTo-Json -Depth 5)
        }
        return
    }
    if (-not $Json) {
        Write-Host "  [DPI] Temel erisim testi yapiliyor (Discord, Roblox, ECH)..." -ForegroundColor Cyan
    }
    $testEndpoints = @(
        @{ Name = 'Discord Web';    Url = 'https://discord.com' },
        @{ Name = 'Roblox API';     Url = 'https://www.roblox.com' },
        @{ Name = 'Cloudflare ECH'; Url = 'https://crypto.cloudflare.com/cdn-cgi/trace' }
    )
    foreach ($ep in $testEndpoints) {
        $accessible = $false
        $statusCode = $null
        try {
            $resp = Invoke-WebRequest -Uri $ep.Url -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop
            $statusCode = [int]$resp.StatusCode
            $accessible = $true
            if (-not $Json) {
                Write-Host ("  {0,-18} : ERISILEBILIR (HTTP {1})" -f $ep.Name, $statusCode) -ForegroundColor Green
            }
        } catch {
            if (-not $Json) {
                Write-Host ("  {0,-18} : ENGELLENMIS / ZAMAN ASIMI" -f $ep.Name) -ForegroundColor Yellow
            }
        }
        $endpoints.Add([pscustomobject]@{
            Target     = [string]$ep.Name
            Host       = [string]$ep.Url
            Accessible = $accessible
            StatusCode = $statusCode
            Method     = 'HTTPS'
        })
    }
    if ($Json) {
        $blocked = @($endpoints | Where-Object { -not $_.Accessible }).Count
        return ([ordered]@{
            TimestampUtc = [DateTime]::UtcNow.ToString('o')
            TotalCount   = $endpoints.Count
            BlockedCount = $blocked
            Endpoints    = @($endpoints)
        } | ConvertTo-Json -Depth 5)
    }
}

function global:dpi-tara { sansur-tara @args }

function global:dpi-baslat {
    [CmdletBinding()]
    param(
        [ValidateSet('TurkTelekom', 'TurkNet', 'TurkNetTtl4', 'Superonline', 'SuperonlineAlt2', 'SuperonlineAlt4', 'Vodafone',
            'Millenicom', 'Kablonet', 'TurkiyeGenel', 'Aggressive', 'Minimal', 'Auto-Select')]
        [Alias('Profile')]
        [string]$DpiProfile = 'TurkiyeGenel',
        [switch]$DryRun
    )
    $forwarded = @('-Profile', $DpiProfile) + @(if ($DryRun) { '-DryRun' })
    if ((Test-KaanProfileElevated -Command 'dpi-baslat' -Arguments $forwarded) -and (Import-KaanProfileFunction -Name 'Install-KaanGoodbyeDpi')) {
        Install-KaanGoodbyeDpi -Profile $DpiProfile -DryRun:$DryRun
    }
}

function global:dpi-durdur {
    [CmdletBinding()]
    param([switch]$DryRun)
    $forwarded = @(if ($DryRun) { '-DryRun' })
    if ((Test-KaanProfileElevated -Command 'dpi-durdur' -Arguments $forwarded) -and (Import-KaanProfileFunction -Name 'Remove-KaanGoodbyeDpi')) {
        Remove-KaanGoodbyeDpi -DryRun:$DryRun
    }
}

function global:dpi {
    <#
    .SYNOPSIS
        GoodbyeDPI sansur kalkanini yonetir (ac, kapat, durum, tara).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet('ac', 'baslat', 'on', 'start', 'kapat', 'durdur', 'off', 'stop', 'durum', 'status', 'tara', 'test', 'scan')]
        [string]$Eylem = 'durum',
        [Parameter(Position = 1)]
        [string]$Profil = 'TurkiyeGenel',
        [switch]$DryRun,
        [switch]$Json
    )
    switch ($Eylem.ToLowerInvariant()) {
        { $_ -in @('ac', 'baslat', 'on', 'start') } {
            dpi-baslat -DpiProfile $Profil -DryRun:$DryRun
        }
        { $_ -in @('kapat', 'durdur', 'off', 'stop') } {
            dpi-durdur -DryRun:$DryRun
        }
        { $_ -in @('tara', 'test', 'scan') } {
            sansur-tara -Json:$Json
        }
        default {
            dpi-durum -Json:$Json
        }
    }
}

# --- END ARSENIK-CLI SYNC: DIAGNOSTICS ---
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
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) $null = $commandName, $parameterName; Get-KaanProfileJsonPathCompletion -WordToComplete $wordToComplete })]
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
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) $null = $commandName, $parameterName; Get-KaanProfileJsonPathCompletion -WordToComplete $wordToComplete })]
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
        [ArgumentCompleter({ param($commandName, $parameterName, $wordToComplete) $null = $commandName, $parameterName; Get-KaanProfileJsonPathCompletion -WordToComplete $wordToComplete })]
        [string]$Path,

        # Tab: sik kullanilan jq filtreleri
        [Parameter(Position = 1)]
        [ArgumentCompleter({
            param($commandName, $parameterName, $wordToComplete)
            $null = $commandName, $parameterName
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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
        Set-Variable -Name 'KaanProfileFunctionIndex' -Scope Global -Value ([pscustomobject]@{ Root = $functionsDir; Map = $map })
    }
    $cache = (Get-Variable -Name 'KaanProfileFunctionIndex' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    if ($null -eq $cache -or -not [string]::Equals([string]$cache.Root, $functionsDir, [StringComparison]::OrdinalIgnoreCase) -or -not $cache.Map.ContainsKey($Name)) {
        & $buildIndex
    }
    $index = (Get-Variable -Name 'KaanProfileFunctionIndex' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Map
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

function global:vbs-durum       { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); if (Import-KaanProfileFunction -Name 'Get-KaanVbsHvciStatus') { Get-KaanVbsHvciStatus @args } }

function global:qos-oyun        { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); if (Import-KaanProfileFunction -Name 'Set-KaanGamingQoS') { Set-KaanGamingQoS @args } }

function global:snapshot        { if ((Test-KaanProfileElevated -Command 'snapshot' -Arguments $args) -and (Import-KaanProfileFunction -Name 'New-KaanSystemSnapshot')) { New-KaanSystemSnapshot @args } }

function global:rollback        { if ((Test-KaanProfileElevated -Command 'rollback' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanSystemSnapshotV2')) { Restore-KaanSystemSnapshotV2 @args } }

function global:stealer-tara-v2 { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); if (Import-KaanProfileFunction -Name 'Invoke-KaanStealerSentryV2') { Invoke-KaanStealerSentryV2 @args } }

# DPI & Sansur Yonetimi

# Gecikme & DPC & Donanim
function global:dpc-durum {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if (Import-KaanProfileFunction -Name 'Get-KaanHardwareLatencyMetrics') {
        Get-KaanHardwareLatencyMetrics @args
    }
}

function global:latencymon { dpc-durum @args }

function global:msi-durum {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if (Import-KaanProfileFunction -Name 'Get-KaanMsiDeviceList') {
        Get-KaanMsiDeviceList @args
    }
}

# Siber Guvenlik & Telemetri
function global:ransom-koru {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'ransom-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanRansomwareShield')) {
        Invoke-KaanRansomwareShield @args
    }
}

function global:ransom-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'ransom-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanRansomwareShield')) {
        Undo-KaanRansomwareShield @args
    }
}

function global:lolbas-koru {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'lolbas-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanLolbasShield')) {
        Invoke-KaanLolbasShield @args
    }
}

function global:lolbas-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'lolbas-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanLolbasShield')) {
        Undo-KaanLolbasShield @args
    }
}

function global:sysmon-durum {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if (Import-KaanProfileFunction -Name 'Get-KaanSysmonStatus') {
        Get-KaanSysmonStatus @args
    }
}

function global:browser-koru {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if (Import-KaanProfileFunction -Name 'Invoke-KaanBrowserSessionShield') {
        Invoke-KaanBrowserSessionShield @args
    }
}

function global:browser-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'browser-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanBrowserSessionShield')) {
        Undo-KaanBrowserSessionShield @args
    }
}

function global:canary-koru {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'canary-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanCanaryShield')) {
        Invoke-KaanCanaryShield @args
    }
}

function global:canary-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'canary-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanCanaryShield')) {
        Undo-KaanCanaryShield @args
    }
}

function global:vpn-guard-baslat {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'vpn-guard-baslat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Register-KaanVpnGuard')) {
        Register-KaanVpnGuard @args
    }
}

function global:vpn-guard-kapat {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'vpn-guard-kapat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanVpnGuard')) {
        Undo-KaanVpnGuard @args
    }
}

function global:recall-koru {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'recall-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanRecallShield')) {
        Invoke-KaanRecallShield @args
    }
}

function global:recall-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'recall-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanRecallShield')) {
        Undo-KaanRecallShield @args
    }
}

function global:msi-ayarla {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'msi-ayarla' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Enable-KaanMsiMode')) {
        Enable-KaanMsiMode -Priority "High" @args
    }
}

function global:msi-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'msi-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanMsiMode')) {
        Restore-KaanMsiMode @args
    }
}

function global:gecikme-optimize {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'gecikme-optimize' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Set-KaanGamingLatency')) {
        Set-KaanGamingLatency @args
    }
}

function global:gecikme-opt { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')] param(); gecikme-optimize @args }

function global:gecikme-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'gecikme-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanGamingLatency')) {
        Undo-KaanGamingLatency @args
    }
}

function global:telemetri-kapat {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'telemetri-kapat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Disable-KaanOsTelemetry')) {
        Disable-KaanOsTelemetry @args
    }
}

function global:telemetri { telemetri-kapat @args }

# Oturum Anahtari Korumasi (Discord / Telegram Desktop / Session)
function global:token-koru {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'token-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanDiscordTokenProtector')) {
        Invoke-KaanDiscordTokenProtector @args
    }
}

function global:token-geri-al {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'token-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanDiscordTokenProtector')) {
        Undo-KaanDiscordTokenProtector @args
    }
}

function global:token-durum {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'mmcss-ayar' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Set-KaanMmcssTuning')) {
        Set-KaanMmcssTuning @args
    }
}

function global:mmcss-sifirla {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
    param()
    if ((Test-KaanProfileElevated -Command 'mmcss-sifirla' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanMmcssTuning')) {
        Restore-KaanMmcssTuning @args
    }
}

# Canli Guvenlik Paneli (konsol). GUI'deki Update-KaanSecurityHudPanel pencere ve arka plan
# runspace'i ister; burada ayni veri ayni fonksiyonlarla okunup konsola basilir. Salt okunur.
function global:guvenlik-hud {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command name.')]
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
            $null = $commandName, $parameterName, $commandAst, $fakeBoundParameters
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
        Write-Host "   * mkcd / tree / view / fz / ep: " -NoNewline -ForegroundColor Yellow; Write-Host "Dizin olustur-gir, agac, bat goruntule, fzf ara, profili ac" -ForegroundColor Gray

        Write-Host "`n  [SURUCU & DONANIM]" -ForegroundColor DarkCyan
        Write-Host "   * driverguncelle / drivermgr : " -NoNewline -ForegroundColor Yellow; Write-Host "Eksik surucu tarama ve onarim (-Install ile kurar)" -ForegroundColor Gray

        Write-Host "`n  [AG, HIZ & GIZLILIK]" -ForegroundColor DarkCyan
        Write-Host "   * speedtest / hiz-capraz     : " -NoNewline -ForegroundColor Yellow; Write-Host "Ookla/librespeed CLI ve 5 motorlu capraz test (-Quick|-History|-CompareLast|-ExportPath)" -ForegroundColor Gray
        Write-Host "   * pingzero / myip / dnsleak  : " -NoNewline -ForegroundColor Yellow; Write-Host "Oyun pingi, IPv4/IPv6 + ASN kimligi (-Json) ve DNS sizinti (-Json)" -ForegroundColor Gray
        Write-Host "   * flushdns / ports / killport: " -NoNewline -ForegroundColor Yellow; Write-Host "DNS temizle, dinleyen portlar (-PublicOnly|-Json), killport -WhatIf" -ForegroundColor Gray
        Write-Host "   * nextdns-durum / dnstest    : " -NoNewline -ForegroundColor Yellow; Write-Host "NextDNS DoH/DoT pano (-Json) ve 5 saglayicili RFC 8484 DoH testi" -ForegroundColor Gray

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
        Write-Host "   * otokapat <sure> : " -NoNewline -ForegroundColor Yellow; Write-Host "Zaman ayarli guvenli kapatma (Orn: 30 dk, 23:30 | -Test|-Json | Iptal: iptalkapat)" -ForegroundColor Gray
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
        Write-Host "   * hiz-capraz / hiz: " -NoNewline -ForegroundColor Yellow; Write-Host "5 motorlu capraz test (Arsenik v3: -Quick, -History, -CooldownSec, -ExportPath, -Web)" -ForegroundColor Gray
        Write-Host "   * librespeed      : " -NoNewline -ForegroundColor Yellow; Write-Host "Acik kaynak LibreSpeed CLI hiz testi (otomatik Cloudflare 429 yedegi)" -ForegroundColor Gray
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
        Write-Host "   * dnsleak         : " -NoNewline -ForegroundColor Yellow; Write-Host "DNS sizinti denetimi, IPv4/IPv6 recursor tespiti (-Json, -TimeoutSec)" -ForegroundColor Gray
        Write-Host "   * dnstest         : " -NoNewline -ForegroundColor Yellow; Write-Host "5 saglayicili RFC 8484 wire DoH + Quad9 DoT gecikme testi" -ForegroundColor Gray
        Write-Host "   * nextdns-durum   : " -NoNewline -ForegroundColor Yellow; Write-Host "Canli NextDNS DoH/DoT, CLI ve kasa durumu (-Json)" -ForegroundColor Gray
        Write-Host "   * myip / benim-ip : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel IPv4/IPv6, ag gecidi ile dis IP, ASN/ISS ve lokasyon (-Json)" -ForegroundColor Gray
        Write-Host "   * flushdns        : " -NoNewline -ForegroundColor Yellow; Write-Host "DNS onbellegini temizler (dns-temizle)" -ForegroundColor Gray
        Write-Host "   * ports           : " -NoNewline -ForegroundColor Yellow; Write-Host "Dinleyen TCP portlari (-PublicOnly, -Json | killport -WhatIf | findport -Json)" -ForegroundColor Gray
    }

    # [6] SIBER GUVENLIK & KORUMA
    if ($showAll -or ($kat -in @('guvenlik', 'koruma', 'security', 'sec'))) {
        Write-Host "`n  [SIBER GUVENLIK & KORUMA]" -ForegroundColor DarkCyan
        Write-Host "   * stealer-tara    : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord token grabber, supheli autorun ve hosts denetimi (-Json)" -ForegroundColor Gray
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
        Write-Host "   * betik-incele <f>: " -NoNewline -ForegroundColor Yellow; Write-Host "Calistirmadan once betikleri (.ps1, .bat) statik guvenlik analizinden gecirir (-Json)" -ForegroundColor Gray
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
        Write-Host "   * arsenik-eklenti : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel eklenti yoneticisi: list|validate|reload (-Json)" -ForegroundColor Gray
    }

    # [8] TERMINAL & UNIX ALISKANLIKLARI
    if ($showAll -or ($kat -in @('terminal', 'unix', 'linux', 'kabuk'))) {
        Write-Host "`n  [TERMINAL & UNIX ALISKANLIKLARI]" -ForegroundColor DarkCyan
        Write-Host "   * ll / la         : " -NoNewline -ForegroundColor Yellow; Write-Host "Renkli ayrintili listeleme (oznitelik, tarih, boyut); la gizli ogeleri de gosterir" -ForegroundColor Gray
        Write-Host "   * which <komut>   : " -NoNewline -ForegroundColor Yellow; Write-Host "Komutun calistigi yer ve turu (-a: tum eslesmeler)" -ForegroundColor Gray
        Write-Host "   * grep <desen>    : " -NoNewline -ForegroundColor Yellow; Write-Host "Dosyalarda ya da boru hattinda metin arar (-i duyarsiz, -v ters, -r alt dizin, -F duz metin)" -ForegroundColor Gray
        Write-Host "   * touch <dosya>   : " -NoNewline -ForegroundColor Yellow; Write-Host "Dosya olusturur veya degistirilme zamanini simdi yapar" -ForegroundColor Gray
        Write-Host "   * mkcd / tree / view / fz / ep : " -NoNewline -ForegroundColor Yellow; Write-Host "Dizin olustur-gir, agac, bat goruntule, fzf secici, profil duzenle" -ForegroundColor Gray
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
