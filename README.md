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
# Kod ve yapılandırma bütünlüğü denetimi
.\Test-KaanIntegrity.ps1

# Tek dosyalık taşınabilir sürüm derleme (output\KaanUtil.ps1)
.\Compile.ps1

# Pester 5.8.0 test paketi
Invoke-Pester -Path .\pester -Output Detailed
```

## Lisans

Bu proje **MIT Lisansı** altında sunulmaktadır. Ayrıntılar için `LICENSE` dosyasına bakın.
