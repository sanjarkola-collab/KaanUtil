# Yerel sürücü deposu (çevrimdışı kurulum)

Windows sıfırlandıktan ya da temiz kurulumdan sonra ağ kartının sürücüsü yoksa internet de yoktur. Bu klasör, o ilk açılışta gereken sürücüleri önceden koyduğunuz yerdir. `driverguncelle -Offline` ve `tools\DriverManager.ps1 -Offline` buradaki `.inf` dosyalarını alt klasörlerle birlikte tarar.

## Klasörler

| Klasör | Ne konur | Örnek belirti (Aygıt Yöneticisi) |
|---|---|---|
| `Chipset\` | Intel Chipset INF, Management Engine (MEI), Serial IO | "PCI Simple Communications Controller" = MEI eksik; "Bilinmeyen Aygıt" çoğunlukla chipset INF eksik |
| `GPU\` | Ekran kartı sürücüsünün açılmış paketi | "Temel Görüntü Bağdaştırıcısı" = NVIDIA sürücüsü eksik |
| `Network\` | Ethernet ve Wi-Fi INF paketleri | Intel I219-V veya Realtek RTL8111. İnterneti geri getiren sürücü budur, ilk bunu koyun. |
| `Audio\` | Realtek High Definition Audio INF paketi | |
| `Storage\` | Intel RST / AHCI denetleyici sürücüleri | |
| `Other\` | Yukarıdakilere girmeyen her şey (kart okuyucu, Bluetooth, USB denetleyici, kamera...) | |

Klasör adları yalnızca düzen içindir; araç hiçbir üretici veya model adına bakmaz. Araç her `.inf`'i okur ve yalnızca bu bilgisayardaki bir aygıtın HardwareID'si veya CompatibleID'si ile eşleşen paketi kurar. Eşleşmeyen paketlere dokunulmaz.

## Paket nasıl konur

1. Sürücüyü internete bağlı başka bir bilgisayarda üreticinin resmi sayfasından indirin.
2. Kurulum dosyası (`.exe`) ise açın. Araç `.exe` çalıştırmaz, yalnızca `.inf`, `.sys`, `.cat` dosyalarını kullanır:
   - **Intel Chipset Device Software:** `SetupChipset.exe -extract <hedef klasör>`
   - **NVIDIA:** kurulum dosyası kendiliğinden açılan bir arşivdir. NanaZip veya 7-Zip ile açın; INF'ler `Display.Driver` klasöründedir.
   - **Diğerleri:** paket `.zip` ise açın. `.exe` ise önce NanaZip ile açmayı deneyin, olmuyorsa üreticinin "extract" seçeneğini kullanın.
3. Açılan klasörü ilgili alt klasöre kopyalayın, örneğin `Drivers\Network\Intel-I219V\`. Bir paketin `.inf`, `.sys` ve `.cat` dosyaları aynı klasörde kalmalıdır.

## USB bellekle taşıma

KaanUtil klasörünün tamamı taşınabilir: `E:\KaanUtil` gibi herhangi bir sürücüye kopyalayabilirsiniz. Yollar her çalıştırmada betiğin bulunduğu yerden bulunur. Sürücüleri internete bağlı bir bilgisayarda bu klasöre koyun, belleği yeni kurulan bilgisayara takın ve `KaanUtil\scripts\driverguncelle.ps1 -Install -Offline` çalıştırın. Profil komutu isterseniz `Register-KaanDriverCommand` çalıştırın. Bellek başka bir harfle takıldığında komutu yeniden çalıştırın; eski satır yenisiyle değiştirilir.

## Güvenlik

- İmzası doğrulanamayan paketler otomatik kurulmaz. `DriverManager -Force` yalnızca etkileşimli, yazılı onayla kurar.
- Çalışan bir aygıtın sürücüsü, depodaki sürüm daha yeni değilse değiştirilmez.
- Kurulum `pnputil /add-driver <inf> /install` ile yapılır. `3010` ve `1641` çıkış kodları "yeniden başlatma gerekli" demektir, araç kendiliğinden yeniden başlatmaz.

## Çalıştırma

```powershell
driverguncelle -Offline -Install        # profil komutu: yalnızca bu klasör, internet yok
.\tools\DriverManager.ps1 -Mode Repair -Offline
.\tools\DriverManager.ps1 -Mode DryRun -Offline   # ne kurulacağını gösterir, hiçbir şey değiştirmez
```

Paketler üretici lisanslarıyla gelir ve yeniden dağıtılamaz. Bu yüzden bu klasörün içeriği git'e girmez; yalnızca bu dosya ve boş alt klasörler izlenir.
