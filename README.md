# KaanUtil

[![Son Sürüm](https://img.shields.io/github/v/release/sanjarkola-collab/KaanUtil?color=%230567ff&label=Latest%20Release&style=for-the-badge)](https://github.com/sanjarkola-collab/KaanUtil/releases/latest)
[![İndirme](https://img.shields.io/github/downloads/sanjarkola-collab/KaanUtil/KaanUtil.ps1?label=Downloads&style=for-the-badge)](https://github.com/sanjarkola-collab/KaanUtil/releases/latest)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%26%207%2B-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6?style=for-the-badge&logo=windows&logoColor=white)
![Lisans](https://img.shields.io/badge/License-MIT-green?style=for-the-badge)

**KaanUtil**, Windows 10 ve Windows 11 (Home, Pro, Enterprise, LTSC; 22H2/23H2/24H2/25H2+) sistemlerini temiz kurulum sonrasında veya günlük bakım sırasında güvenle optimize etmek, gereksiz telemetri/AI/reklam yükünü azaltmak, şifreli DNS ve ağ araçlarını yönetmek, sürücüleri onarmak ve yazılımları tek tıkla kurmak için geliştirilmiş **PowerShell + WPF** masaüstü aracıdır.

Tüm değişiklikler **tek-sahip kayıt defteri sözleşmesi (single-owner registry contract)**, **önce-tara canlı durum tespiti**, **otomatik durum yedeği + atomik LIFO geri alma (`Undo`)** ve **`-DryRun` ön izleme** ilkeleriyle tasarlanmıştır.

---

## Öne Çıkan Yetenekler

| Alan | Kapsam |
| --- | --- |
| **Modern Fluent Arayüz & Temalar** | **8 seçilebilir tema + Auto** (`Light`, `Dark`, `Midnight`, `Catppuccin`, `Nord`, `Emerald`, `Obsidian`, `Sepia`), otomatik tema/yazı ölçeği kalıcılığı, **tam genişlik uygulama kataloğu + yatay hızlı eylem çubuğu**, `▾`/`▸` sayaçlı kategori başlıkları, `WindowChrome` ekranı kaplama / `WorkArea` taşma koruması, **C# `FastCardFactory` + paralel 32x32 ikon ön yükleme**, %150–%175 High-DPI responsive yerleşim ve tam klavye kısayolları (`Ctrl+1..8`, `Ctrl+F/K`, `Ctrl+L`, `Alt+Harf`, `F1`) |
| **Sistem, Gecikme & Çekirdek** | MSI Mode (GPU/NIC), CPU Core Parking & Power Throttling, MMCSS oyun/tepkisellik profili, `GlobalTimerResolutionRequests`, `Win32PrioritySeparation`, Başlangıç Uygulama Gecikmesi kapatma (`Serialize`), DPC/ISR gecikme teşhisi |
| **Gizlilik, AI & 2026 Debloat** | Windows AI / Recall / Click to Do / Copilot politikaları (`AllowCopilotRuntime`, `BingChat\IsUserEligible`, **`systemAIModels` CapabilityAccess Deny**), Paint / Notepad / Edge / Office / **Google Chrome Gemini & GenAI** kurumsal ilkeleri, OFGB reklam temizliği, M365 Copilot kurulum & bildirim temizliği, Başlat Arama WebView2 kapatma, Başlat kullanıcı bilgisi gizleme, Windows 11 klasik sağ tık menüsü |
| **SecureCore & Siber Güvenlik** | LSA RunAsPPL, Defender ASR Tier 1 (Block) & Tier 2 (Audit-first), Cloud/Network/PUA koruması, WSH/Office Makro/SMBv1 sertleştirme, Sysmon Modular, Stealer Sentry V2, Canary Sentry honeypot, HardeningKitty & PersistenceSniper (salt okunur) |
| **Şifreli DNS (NextDNS) & Ağ** | Sadeleştirilmiş **NextDNS-odaklı DNS yönetimi** (NextDNS CLI otomatik WinGet kurulumu + NextDNS Normal/Strict Windows DoH + güvenli DHCP sıfırlama), yerel DPAPI kasalı NextDNS Profil/API yönetimi, canlı DNS sızıntı/hız testi; düzeltilmiş ISS tabanlı **GoodbyeDPI** profilleri, otomatik DPI benchmark (`discord.com` + `pastebin.com`), NextDNS çakışma algılama, tek tık `WPFDpiStop` ve canlı `✓ Uygulandı` rozeti |
| **Sistem Bakım & Kalıntı Denetimi** | **Artık & Hayalet Kalıntı Denetimi** (ölü/yinelenen `PATH`, kırık `.lnk` kısayollar, yetim Uninstall kayıtları, hayalet servisler, CrashDump/WER boyutu — salt okunur), **Sistem Doktoru** (`chkdsk` → `DISM /RestoreHealth` → `sfc /scannow` + WMI + Windows Update), PS7 uyumluluk vekilini koruyan güvenli geçici dosya temizliği |
| **Modüler Sürücü Yöneticisi** | `tools\DriverManager.ps1` + 5 modüllü `tools\drivermanager\` mimarisi ve `scripts\driverguncelle.ps1` ile çevrimiçi/çevrimdışı sürücü envanteri, eksik sürücü onarımı ve eski DriverStore temizliği |
| **Uygulama & AppX Yönetimi** | 395 uygulama kataloğu (`WinGet`: 393 / `Chocolatey`: 318 / `Scoop`: **161** doğrulanmış ID; `UniGetUI`, `Bulk Crap Uninstaller`, `btop4win`, `Wintoys`, `Figma` dahil), geliştirici/oyuncu/güvenlik/ofis paket ön ayarları, 11 bölümlü simetrik `tr-TR`/`en-US` yerelleştirme sözleşmesi ve korumalı izin listeli (`appx_allowlist.json`) güvenli AppX temizliği |
| **Gömülü Arsenik CLI Profili** | `assets\KaanProfile.ps1` (6 bloklu AST senkron: `CORE`, `SYSTEM`, `TOOLS`, `SPEEDTEST`, `DNS`, `DIAGNOSTICS`; 216 fonksiyon) üzerinden [`arsenik-cli`](https://github.com/sanjarkola-collab/arsenik-cli) ile senkronize konsol yardımcıları: modüler **Speedtest (`speedtest\{core,engines,history,profiles}.ps1`)** ve **`hiz-capraz`** (`-Quick`/`-History`/`-CompareLast`/`-ExportPath *.md|*.csv|*.json`), `otokapat -Test -Json`, zero-process Git rozetleri (`Get-ArsenikGitBranch`) + OSC 9;9 CWD prompt, `PSReadLine` sır-sızıntı (`-AddToHistoryHandler`) koruması, `mkcd`/`tree`/`view`/`fz`/`ep`, `guncelle`/`guncelle-tam`/`guncelle-sistem`/`guncelle-full`/`wau`, `cliguncelle`, `sistem-saglik`, `nextdns-durum`, `arsenik-doktor`, `zd`, `dosya-hash` |

---

## Hızlı Başlangıç (Uzaktan Çalıştırma / `irm`)

> **KaanUtil Yönetici (Administrator) yetkisiyle çalıştırılmalıdır.** Standart bir terminalden başlatıldığında `run.ps1` otomatik olarak UAC yükseltmesi ister ve tüm CLI parametrelerini alt sürece güvenle aktarır.

**En Son Kararlı Sürüm (Önerilen — Fail-Closed SHA-256 Doğrulamalı):**

```powershell
irm "https://raw.githubusercontent.com/sanjarkola-collab/KaanUtil/master/run.ps1" | iex
```

**Belirli Bir Sürümü Sabitleyerek Çalıştırma (ör. `v26.12.20`):**

```powershell
& ([ScriptBlock]::Create((irm "https://raw.githubusercontent.com/sanjarkola-collab/KaanUtil/master/run.ps1"))) -Ref v26.12.20
```

**Fork Deposu veya Private Cloudflare Worker Üzerinden Çalıştırma:**

```powershell
# Kendi fork deponuzdan (UAC yükseltmesi sonrasında da korunur)
$env:KAANUTIL_REPO = 'kullaniciadi/KaanUtil'
irm "https://raw.githubusercontent.com/$env:KAANUTIL_REPO/master/run.ps1" | iex

# Private depo / Cloudflare Worker dağıtımı üzerinden
irm "https://<worker-adresiniz>" | iex
```

### Yönetici Terminali Nasıl Açılır?

- **Başlat menüsü:** Başlat simgesine sağ tıklayın → *Terminal (Yönetici)* veya *Windows PowerShell (Yönetici)*
- **Klavye kısayolu:** `Win` tuşuna basın, `Terminal` veya `PowerShell` yazın ve `Ctrl + Shift + Enter` ile başlatın

---

## Yerel Başlatma ve Taşınabilir Paket

Depo kök dizininden veya açılmış `KaanUtil_Release.zip` klasöründen başlatabilirsiniz:

- **Grafik Arayüz (Önerilen):** `KaanUtil-Baslat.cmd` dosyasına çift tıklayın veya PowerShell'den çalıştırın:
  ```powershell
  .\Start-KaanUtil.ps1
  ```
- **Ön İzleme (`-DryRun`) veya Çevrimdışı Kip (`-Offline`):**
  ```powershell
  .\Start-KaanUtil.ps1 -DryRun
  .\Start-KaanUtil.ps1 -Offline
  ```
- **Doğrudan Çekirdek Başlatıcı:**
  ```powershell
  .\run.ps1
  ```

---

## Otomasyon ve Ön Ayarlar (Presets)

`run.ps1` ve `Start-KaanUtil.ps1`, `-Preset`, `-DryRun`, `-ApplyAll`, `-Config`, `-OnlyApps`, `-Undo`, `-Offline`, `-Terminal`, `-Unattended` ve `-KaanSuite` parametrelerini doğrular ve UAC yükseltmesi sonrasında Base64 JSON zarfıyla (`KAANUTIL_ARGS_B64`) korur:

```powershell
# Uzaktan ön izleme (sisteme dokunmadan planı gör)
& ([ScriptBlock]::Create((irm "https://raw.githubusercontent.com/sanjarkola-collab/KaanUtil/master/run.ps1"))) -Preset Standard -DryRun

# Yerel depodan / taşınabilir paketten ön ayar uygula
.\Start-KaanUtil.ps1 -Preset Standard -ApplyAll

# Modüler optimizasyon paketi ön izlemesi
.\Start-KaanUtil.ps1 -KaanSuite -DryRun

# Derlenmiş tek dosyalık betikle katılımsız çalışma
.\output\KaanUtil.ps1 -Preset Standard -ApplyAll -Unattended
```

| Ön Ayar | Kapsam |
| --- | --- |
| `Standard` | Çoğu kullanıcı için dengeli sistem, gizlilik, şifreli DNS ve bakım ayarları |
| `Minimal` | Temel gizlilik, telemetri ve PUA koruması içeren en sade profil |
| `Advanced` | Güvenlik sertleştirme (SecureCore), düşük gecikme ve AI/OneDrive temizliği dahil ileri düzey profil |
| `AppxDefault` | Sık kullanılan gereksiz yerleşik AppX paketlerinin güvenli temizliği |
| `AppxAdvanced` | Genişletilmiş yerleşik AppX paketi temizlik listesi |
| `KaanDeveloper` | Geliştirici araçları (VS Code, Git, Docker Desktop, Node.js, Python 3.13, Bun, Windows Terminal, DBeaver, Postman vb.) |
| `KaanGamer` | Oyuncu araçları (Steam, Discord, OBS Studio, VLC, 7-Zip, Spotify, Brave, Epic Games) |
| `KaanSecurity` | Güvenlik ve ağ analizi (Wireshark, Nmap, Sysinternals, System Informer, Git, Python 3.13, PuTTY, 7-Zip) |
| `KaanOffice` | Günlük ve ofis araçları (Chrome, LibreOffice, SumatraPDF, 7-Zip, Telegram, WhatsApp) |

Ön ayar tanımları: [`config/preset.json`](https://github.com/sanjarkola-collab/KaanUtil/blob/master/config/preset.json)

---

## Güvenlik, Bütünlük ve Dağıtım Mimarisi

- **Fail-Closed SHA-256 Doğrulama:** `run.ps1`, GitHub Releases üzerinden `KaanUtil.ps1` ve `release-checksums.txt` varlıklarını indirir; SHA-256 uyuşmazlığında veya liste eksikliğinde çalıştırmayı koşulsuz durdurur.
- **Sıfır Düz Metin Sır (Zero Plaintext Secrets):** NextDNS Profil ID ve API anahtarları yalnızca yerel makinede Windows DPAPI ile şifrelenir; depo dosyalarına asla düz metin anahtar yazılmaz.
- **Kültür Bağımsız Güvenlik (`tr-TR` Safe):** Türkçe Windows'ta `I`/`ı` ve `İ`/`i` vaka eşleşme hatalarını önlemek için `OrdinalIgnoreCase`, `CultureInvariant` ve `ToLowerInvariant()` zorunlu kılınır ve CI tarafından test edilir.
- **İnce Taşınabilir Paketler:** Kullanıcı paketi `KaanUtil_Release.zip` **1,47 MB** (`1.541.669` bayt / `< 2 MB` sert bütçe; `RAW:` gömme + AST yorum sıkıştırma + kayıpsız PNG optimizasyonu, WinPS 5.1 == PS 7+ bayt-özdeş `KaanUtil.ps1` SHA-256) olarak üretilir; yeniden dağıtılabilir çevrimdışı varlıklar ayrı `KaanUtil_Offline_Assets.zip` arşivinde paketlenir.
- **Private Depo / Cloudflare Worker:** `tools\distribution\Deploy-Worker.ps1` ile kurulan Worker `/health`, `/release-checksums.txt`, `/KaanUtil.ps1`, `/KaanUtil_Release.zip` ve `/KaanUtil_Offline_Assets.zip` uçlarını sunar.

---

## Uyumluluk ve Gereksinimler

- **İşletim Sistemi:** Windows 10 ve Windows 11 (x64; 22H2 / 23H2 / 24H2 / 25H2+)
- **PowerShell:** Windows PowerShell **5.1** ve PowerShell **7+** (`pwsh`) ile tam uyumlu
- **Yetki:** Sistem ve kayıt defteri işlemleri için **Yönetici (Administrator)** yetkisi

---

## Doğrulama, Derleme ve Paketleme

```powershell
# Kod, JSON, XAML ve ön ayar bütünlüğü denetimi (0 hata zorunlu)
.\Test-KaanIntegrity.ps1

# Statik kod analizi (PSScriptAnalyzer 1.25.0)
Invoke-ScriptAnalyzer -Path . -Settings .\lint\PSScriptAnalyser.ps1 -Recurse

# Gömülü KaanProfile.ps1 hijyen ve arsenik-cli parite denetimi
.\tools\Test-KaanProfileSync.ps1
.\tools\Sync-KaanProfile.ps1 -ArsenikPath <arsenik-cli-dizini> -Check

# Çift-motor doğrulama (WinPS 5.1 == PS 7+ bayt-özdeş derleme) ve paketler
.\Compile.ps1 -Release
.\tools\New-KaanRelease.ps1

# Pester 5.8.0 birim ve E2E test paketleri
Invoke-Pester -Path 'pester\*.Tests.ps1' -Output Detailed
Invoke-Pester -Path 'pester\e2e\*.Tests.ps1' -Output Detailed
```

---

## Lisans

Bu proje **MIT Lisansı** altında sunulmaktadır. Ayrıntılar için [`LICENSE`](LICENSE) dosyasına bakın.
