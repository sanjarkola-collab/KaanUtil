# KaanUtil

**KaanUtil**, Windows 10 ve Windows 11 sistemlerini (Home, Pro, Enterprise, LTSC; 22H2/23H2/24H2+) yeni kurulum sonrasında veya sistem sıfırlaması sonrasında kişisel kullanıma hazırlamak, gereksiz telemetri ve arka plan yükünü azaltmak, şifreli DNS/ağ araçlarını yapılandırmak, sürücüleri yönetmek ve tek tıkla yazılım kurmak için geliştirilmiş PowerShell + WPF masaüstü aracıdır.

## Uyumluluk ve Gereksinimler

- **İşletim Sistemi:** Windows 10 ve Windows 11 (x64, tüm modern sürümler)
- **PowerShell:** Windows PowerShell **5.1** ve PowerShell **7+** ile tam uyumlu
- **Yetki:** Sistem ve kayıt defteri değişiklikleri için **Yönetici (Administrator)** yetkisi önerilir (yükseltme otomatik istenir)

## Başlatma

Depo kök dizininden aşağıdaki yöntemlerden biriyle başlatabilirsiniz:

- **Grafik Arayüz (Önerilen):** `KaanUtil-Baslat.cmd` dosyasına çift tıklayın veya PowerShell'den çalıştırın:
  ```powershell
  .\Start-KaanUtil.ps1
  ```
- **Ön İzleme (Dry-Run) veya Çevrimdışı Kip:**
  ```powershell
  .\Start-KaanUtil.ps1 -DryRun
  .\Start-KaanUtil.ps1 -Offline
  ```
- **Doğrudan Çekirdek Giriş Noktası:**
  ```powershell
  .\run.ps1
  ```

## Temel Özellikler

- **Sistem Ayarları ve Güvenli Geri Alma:** Kayıt defteri ve servis optimizasyonları, değişiklik öncesi otomatik durum yedeği ve geri alma (`Undo`) desteği
- **Uygulama ve AppX Yönetimi:** Winget/Chocolatey tabanlı toplu uygulama kurulumu ve istenmeyen yerleşik AppX paketlerinin temizliği
- **Ağ, DNS ve Gizlilik Araçları:** Cloudflare, Quad9, AdGuard ve Google genel DNS/DoH profilleri (isteğe bağlı özel NextDNS profil kimliği desteği) ve GoodbyeDPI profilleri
- **Sürücü Yönetimi:** `scripts\driverguncelle.ps1` ve `tools\DriverManager.ps1` üzerinden eksik/sorunlu sürücü taraması ve onarımı
- **PowerShell Profili:** `assets\KaanProfile.ps1` ile geliştirici ve sistem yöneticisi konsol yardımcıları

## Doğrulama, Derleme ve Test

```powershell
# Kod, JSON ve XAML bütünlüğü denetimi (0 hata zorunlu)
.\Test-KaanIntegrity.ps1

# Statik kod analizi (PSScriptAnalyzer 1.25.0)
Invoke-ScriptAnalyzer -Path . -Settings .\lint\PSScriptAnalyser.ps1 -Recurse

# Tek dosyalık sürüm derleme (output\KaanUtil.ps1 ve output\release-checksums.txt)
.\Compile.ps1 -Release

# Pester 5.8.0 birim ve E2E test paketleri
Invoke-Pester -Path 'pester\*.Tests.ps1' -Output Detailed
Invoke-Pester -Path 'pester\e2e\*.Tests.ps1' -Output Detailed
```

## Taşınabilir Sürüm Paketi (`KaanUtil_Release.zip`)

Doğrulanmış taşınabilir arşiv üretmek için:

```powershell
# Bütünlük testi + Compile.ps1 -Release + SHA-256 doğrulama + KaanUtil_Release.zip
.\tools\New-KaanRelease.ps1

# Özel hedef konuma (ör. Masaüstü) üretmek için
.\tools\New-KaanRelease.ps1 -ZipOutputPath "$env:USERPROFILE\Desktop\KaanUtil_Release.zip"

# Yalnızca yerel çevrimdışı USB kullanımı için (lisans gereği GitHub Release'e yüklenmez)
.\tools\New-KaanReleaseZip.ps1 -IncludeNonRedistributable
```

## Fail-Closed SHA-256 Doğrulama, Fork ve Cloudflare Worker Dağıtımı

- **Tek Satır Uzaktan Kurulum:** `run.ps1`, GitHub Releases üzerinden `KaanUtil.ps1` ve `release-checksums.txt` varlıklarını indirir; SHA-256 uyuşmazlığında veya liste eksikliğinde çalıştırmayı koşulsuz durdurur (fail-closed). Sürüm sabitlemek için `-Ref v26.XX.XX` kullanabilirsiniz.
- **Fork Desteği:** Başlatmadan önce `$env:KAANUTIL_REPO = 'kullanici/KaanUtil'` ayarlandığında UAC yükseltmesi sonrasında da aynı fork deposu korunur.
- **Private Depo / Cloudflare Worker:** `tools\distribution\Deploy-Worker.ps1` ile kurulan Worker `/health`, `/release-checksums.txt`, `/KaanUtil.ps1` ve `/KaanUtil_Release.zip` uçlarını sunar (`irm https://<worker> | iex`).

## Lisans

Bu proje **MIT Lisansı** altında sunulmaktadır. Ayrıntılar için `LICENSE` dosyasına bakın.
