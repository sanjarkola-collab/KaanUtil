# KaanUtil Pro — Windows 10 & 11 Optimizasyon ve Güvenlik Paketi

[![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%7C%2011%20(24H2%20Ready)-blue.svg)](https://microsoft.com/windows)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%20%7C%207.x-5391FE.svg)](https://github.com/PowerShell/PowerShell)
[![Engine](https://img.shields.io/badge/Engine-KaanUtil%20Native%20Core-00d2ff.svg)](#)
[![Status](https://img.shields.io/badge/Status-Active%20Production-success.svg)](#)

**KaanUtil Pro**, Windows 10 ve Windows 11 (24H2 dahil) sistemler için geliştirilmiş; sistem gecikmesini (DPC/ISR) minimize eden, gereksiz arka plan servislerini ve telemetriyi temizleyen, paket yönetimini merkezileştiren ve sistem teşhisini tek tıkla gerçekleştiren profesyonel bir optimizasyon motorudur.

---

## ⚡ Temel Özellikler

### 1. 🚀 CrysisTweaks (Maksimum Oyun & Düşük Gecikme)
- **Windows 11 24H2 Recall & AI Telemetry Kısıtlama:** AI snapshot ve AICore telemetrisini devre dışı bırakır.
- **DWM Düşük Gecikme & HAGS:** Donanım hızlandırmalı GPU planlama ve optimize flip kuyruğu.
- **MMCSS & Ses/Giriş Gecikme Optimizasyonu:** DPC/ISR ses çatlamalarını ve fare/klavye yanıt gecikmesini önler.
- **GameDVR & Xbox AppCapture Temizliği:** Arka planda FPS düşüşüne neden olan video kayıt işlemlerini durdurur.
- **TCP NoDelay & Network Throttling İptali:** Ağ paket gecikmesini düşürür ve ping sürelerini iyileştirir.
- **Zorunlu Geri Alma (Mandatory Undo):** Uygulanan her ayarın eksiksiz bir geri alma mekanizması mevcuttur.

### 2. 🛡️ DPI & CrysisConfig (Ağ Güvenliği & Donanım Teşhisi)
- **DPI Aşma / Sansür Atlama:** GoodbyeDPI ve Zapret motorları ile güvenli ve engelsiz internet.
- **Dahili Hız Testi (SpeedTest):** Anlık indirme ve yükleme bant genişliği ölçümü.
- **DNS Sızıntı Testi (DNS Leak Test):** Yapılandırılan DNS sunucusunun sızıntı denetimi.
- **MSI Modu Denetleyici:** Donanım aygıtlarının Message Signaled Interrupts (MSI) durumunu listeleme ve optimize etme.
- **Sistem Doktoru (System Doctor):** DISM, SFC, WMI havuzu ve TCP/IP ağ yığınını tek tıkla onarma.
- **Geri Yükleme Noktası Oluşturucu:** Sistemde işlem yapmadan önce anında Windows Geri Yükleme Noktası alma.

### 3. 📦 Uygulama Mağazası (#1 Pro Araçlar Entegre)
- **Scoop:** Kullanıcı dizininde (`~/scoop`), UAC gerektirmeyen taşınabilir CLI ve runtime yöneticisi.
- **Ninite:** Web tabanlı, sessiz ve bloatware içermeyen toplu kurulum aracı.
- **UniGetUI:** Winget, Chocolatey, Scoop ve Pip paketlerini tek arayüzde birleştiren yönetim konsolu.
- **Revo Uninstaller Pro:** Lisanslı derin yazılım kaldırma aracı (otomatik lisans kopyalama destekli).
- **WinRAR Pro:** Otomatik lisans (`rarreg.key`) entegrasyonu.
- **Win11Debloat & Güvenlik Araçları:** Güncel açık kaynaklı temizlik betikleri.

---

## 🏁 Hızlı Başlangıç

### Gereksinimler
- Windows 10 (1809+) veya Windows 11 (21H2, 22H2, 23H2, 24H2)
- Yönetici Yetkileri (Administrator Terminal)

### Çalıştırma
Projeyi doğrudan PowerShell üzerinden çalıştırmak için:

```powershell
# Geliştirme Ortamı veya Tekil Paket
cd "C:\Users\Diab0\Desktop\Kaan Proje\kaanutil"
powershell -ExecutionPolicy Bypass -NoProfile -File .\output\KaanUtil.ps1
```

Derlenmemiş kaynak koddan çalıştırmak için:
```powershell
powershell -ExecutionPolicy Bypass -NoProfile -File .\scripts\start.ps1
```

---

## 🛠️ Derleme ve Bütünlük Testi

KaanUtil Pro, güvenilirliğini doğrulamak için katı kurallar ve otomatik test motoruna sahiptir:

```powershell
# 1. Kod ve Yapılandırma Bütünlük Doğrulaması (AST, JSON, XAML, WPF Prefix)
.\Test-KaanIntegrity.ps1

# 2. Tek Parça Dağıtım Paketi Derleme
.\Compile.ps1
```

---

## 🔐 Lisanslar ve Özel Entegrasyonlar
Kullanıcıya ait lisans anahtarları (`rarreg.key` ve `revouninstallerpro5.lic`), `C:\Users\Diab0\Documents\Licenses` klasöründen okunur ve kurulum anında ilgili hedef yazılım dizinlerine güvenle yerleştirilir.

---

## 👥 Katkıda Bulunanlar ve Mimari
- **Baş Geliştirici & Sistem Mimarı:** Kaan (@Diab0)
- **Yapay Zeka Destekli Motor:** Antigravity Frontier Orchestrator (GLM 5.3 Flash, DeepSeek, GPT-4o)
- **Lisans:** Açık Kaynak Topluluk Sürümü
