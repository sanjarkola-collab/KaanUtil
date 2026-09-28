# KaanUtil

Windows 10 / 11 için çevrimdışı çalışan optimizasyon, güvenlik (stealer / kötü amaçlı yazılım koruması) ve sürücü aracı. Yönetici yetkisi ister.

## Çalıştırma

```
KaanUtil-Baslat.cmd                 menü
KaanUtil-Baslat.cmd -Gui            pencere
KaanUtil-Baslat.cmd -Gui -DryRun    pencere, hiçbir şey değiştirilmez
KaanUtil-Baslat.cmd -Gui -Offline   internet kullanılmaz
```

Klasör taşınabilir (USB bellek dahil); yollar her çalıştırmada bulunur.

## Sürücüler

`Drivers\` altına açılmış sürücü paketlerini koyun, sonra:

```
powershell -ExecutionPolicy Bypass -File scripts\driverguncelle.ps1 -Install -Offline
```

Ayrıntı: `Get-Help .\scripts\driverguncelle.ps1 -Full`

## Lisans dosyaları

WinRAR (`rarreg.key`) ve Revo Uninstaller Pro (`revouninstallerpro5.lic`) lisansları kullanıcının `Belgeler\Licenses` klasöründen okunur; depoda lisans yoktur.

## Geliştirme

```
.\Test-KaanIntegrity.ps1     # AST, JSON, XAML ve yapılandırma denetimi (0 hata gerekir)
.\Compile.ps1                # output\KaanUtil.ps1 tek dosya paketi
Import-Module Pester -RequiredVersion 5.8.0 -Force; Invoke-Pester -Path pester
```

Kurallar: `AGENTS.md`. Mimari: `SPEC.md`. Lisans: `LICENSE` (MIT, ChrisTitusTech/winutil çatalı).
