# Bilerek Dahil Edilmeyen Ayarlar

KaanUtil'in en katı kuralı: **ölçüm kanıtı olmayan ayar eklenmez.**

Bu belge, popüler "Windows latency tweak" listelerinde sık geçen ama KaanUtil'e
**alınmayan** ayarları ve gerekçelerini listeler. Kaynak: `kaanrepobesle`
koleksiyonundaki 27 deponun taranması ve depoların kendi ölçüm verileri.

Üç kategori var:

| Etiket | Anlamı |
|---|---|
| 🔴 **ZARARLI** | Ölçülmüş şekilde durumu kötüleştiriyor |
| 🟠 **YANLIŞ** | Yazarın iddia ettiğinin tersini yapıyor |
| ⚪ **KANITSIZ** | Hiçbir kaynakta WinDbg/xperf doğrulaması yok |

---

## 🔴 Ölçülmüş şekilde zararlı

### `NetworkThrottlingIndex = 0xFFFFFFFF`

En yaygın "oyun tweak"i, ve **ters etki yapıyor.**

GamingPCSetup'ın xperf DPC/ISR karşılaştırmasında `NDIS.sys` DPC gecikmesi,
throttling **kapalıyken belirgin şekilde artıyor**. Sebep: throttling zaten
yalnızca ~10 paket/ms (≈15 Mbps) üstünde devreye giriyor; oyun trafiği o eşiğe
hiç ulaşmıyor. Kapatmak fayda sağlamıyor, sadece NDIS'in toplu işleme
davranışını bozuyor.

> Kaynak: `GamingPCSetup/CONTENT/RESEARCH/NETWORK/README.md`

**KaanUtil ne yapıyor:** Zararlı `0xFFFFFFFF` değerini **yazmıyor**. Bunun yerine
Windows varsayılanı olan **`10`** değerini açıkça yazıyor
(`Optimize-KaanNetworkLatency.ps1`, `Set-KaanGamingLatency.ps1`) — yani başka bir
"tweak" aracının bozmuş olabileceği değeri varsayılana geri getiriyor.
Bu satır önceden "değeri olduğu gibi bırakıyor" diyordu; kod değeri yazdığı için
yanlıştı.

### `DpcWatchdogProfileOffset = 0`, `DpcTimeout = 0`, `DpcWatchdogPeriod = 0`

Bunlar gecikmeyi düşürmez — **DPC watchdog'unu kapatır** (BSOD `0x133`).
Yani asıl gecikme sorununu tespit eden mekanizmayı susturur. Bir sürücü
DPC'de takılırsa sistem artık uyarmaz, sessizce donar.

> Kaynak: `Windows-11-Latency-Optimization/Latency Tweaks.reg`

### `Set-NetOffloadGlobalSetting -ReceiveSideScaling Disabled`

RSS'i kapatmak tüm NDIS DPC'lerini **tek CPU'ya (genelde CPU 0)** yığar.
PC-Tuning ve GamingPCSetup'ın ikisi de tam tersini öneriyor: RSS açık kalmalı,
taban işlemci CPU 2'ye taşınmalı.

**KaanUtil ne yapıyor:** RSS'i **açık tutuyor**, `BaseProcessorNumber = 2`.

### `Interrupt Moderation = Off`

Ölçüm: Off modunda 30 saniyede **2,65 milyon kesme**. Medium modunda DPC'lerin
%90'ı ≤1 µs ve kullanıcı deneyiminde fark yok.

**KaanUtil ne yapıyor:** **Medium** kullanıyor.

### `FeatureSettingsOverride = 3` (Spectre/Meltdown kapatma)

Ciddi güvenlik açığı. Modern CPU'larda ölçülen kazanç ≈ 0.
`Windows-11-Latency-Optimization` bunu kendi dosyasında bilinçli olarak
**yorum satırı** yapmış.

---

## 🟠 Yazarın iddia ettiğinin tersini yapıyor

### `Win32PrioritySeparation = 0x24`

Yorumu "ön plan uygulamalarına öncelik ver" diyor. Gerçekte `0x24` =
Short / Variable / **PsPrioritySeparation 0** — yani ön plan artışı **sıfır**.

Doğru değer **`0x26` (38)**. KaanUtil bunu kullanıyor.

> Ek not: Winrift bu değeri `"0x00000024"` **string** olarak `REG_DWORD`'e
> veriyor; PowerShell hex string'i int'e çevirmez, yani ayar hiç uygulanmıyor.

### `RawMouseThrottleDuration = 20`

PC-Tuning'in ölçtüğü aralık: min `0x3`, varsayılan `0x8`, maks `0x14`.
Decimal 20 = `0x14` = **maksimum throttle**. Dosyanın adı "mouse_throttling"
ama etkisi arka plan pencere mesaj hızını 8 ms'den 20 ms'ye **kötüleştirmek**.

### `useplatformclock true`

GamingPCSetup'ın HAL denetim tablosu: tanımsız == false, yani varsayılan
zaten kapalı. `true` yapmak HPET'i platform saati olarak **zorlar** ve TSC'yi
devre dışı bırakır.

**KaanUtil ne yapıyor:** Değeri `no` yazmıyor — **siliyor** (`bcdedit
/deletevalue`), çünkü Windows varsayılanı "tanımsız"dır, "no" değil.

### `[Computer\HKEY_CURRENT_USER\...]` başlıklı .reg blokları

`Computer\` öneki geçerli bir kayıt defteri yolu değildir. Regedit bu blokları
**import edemez**. Dosya "uygulandı" der, hiçbir şey olmaz.

---

## ⚪ Kanıtsız

Aşağıdakilerin hiçbirinde WinDbg sembolü, xperf ölçümü veya kernel kaynak
referansı yok. Modern Windows kernelinin bu değerleri okuduğuna dair kanıt
sunulmamış:

`IRQ0Priority` · `IRQ8Priority` · `IRQ16Priority` (NT4/2000 kalıntısı) ·
`UnlimitDpcQueue` · `ThreadBoostType` · `ThreadSchedulingModel` ·
`SchedulerAssistThreadFlagOverride` · `DeepIoCoalescingEnabled` ·
`ForegroundBoost` · `InterruptSteeringFlags` · `SerializeTimerExpiration` ·
`Cstates` · `LargeSystemCache`

### Özel durum: `PciLatencyTimerControl` / `IoLatencyCap`

`mouclass`, `USBHUB3`, `USBXHCI`, `Wdf01000` gibi rastgele servis anahtarlarına
yazılıyor. Bu sürücülerin böyle bir parametre okuduğuna dair kanıt yok —
üstelik **PCI Latency Timer PCIe'de zaten mevcut değil**.

Bir varyantı doğrudan `HKLM\SYSTEM\CurrentControlSet\Services` **kök
anahtarına** değer yazıyor. Hiçbir bileşen orayı okumaz. Kesin no-op.

### Özel durum: `"Latency Sensitive" = "True"`

Bu isim MMCSS **görev profillerine** aittir
(`Multimedia\SystemProfile\Tasks\*`), PCI cihaz parametresi değil.
Yanlış yere kopyalanmış.

---

## Sınırlı / koşullu olarak dahil edilenler

Bunlar gerçek ama **koşullu** — KaanUtil bir kapının arkasına koyuyor:

| Ayar | Koşul |
|---|---|
| `GlobalTimerResolutionRequests = 1` | **Yalnızca Windows 11 / Server 2022+.** Bu kernel sembolü Win10'un hiçbir sürümünde yok (IDA + kernel karşılaştırmasıyla kanıtlanmış). Win10'da yazmak plasebodur. |
| `disabledynamictick yes` | **Varsayılan olarak kapalı.** Bu depolarda ölçülmüş bir frametime/DPC kazancı yok; Atlas gibi olgun projeler bu ayara hiç dokunmuyor. Dizüstünde pil ömrünü kısaltır. `-EnableDynamicTickTweak` ile açılır, mobil şasi algılanırsa `-ForceOnBattery` de gerekir. |
| `TcpAckFrequency=1` / `TCPNoDelay=1` | Gerçek ve belgelenmiş, ama **yalnızca TCP'yi** etkiler. UDP kullanan FPS oyunlarında etkisi **yoktur** — "ping düşürür" iddiası bu yüzden yanlıştır. Arayüzde bu şekilde etiketlenir. |
| `EPP = 0` / `CPMINCORES = 100` | Dizüstünde varsayılan olarak **yalnızca AC (fişe takılı) profiline** uygulanır. Pil profiline uygulamak için `-ApplyToBattery` gerekir. |
| MSI Mode | Bazı anakart/GPU kombinasyonlarında açılış sorunu yapabilir. `.reg` + `.json` çift yedekle uygulanır; değer daha önce hiç yoksa geri alma stanzası `"MSISupported"=-` (sil) olur. |

---

## Yöntem

Bir ayarın KaanUtil'e girmesi için şunlardan **en az biri** gerekir:

1. Microsoft'un resmî dokümantasyonunda belgelenmiş olması
2. Bir depoda WinDbg sembol okuması veya xperf/ETW ölçümü ile doğrulanmış olması
3. Doğrudan gözlemlenebilir ve geri alınabilir bir davranış değişikliği üretmesi

Bunların hiçbiri yoksa ayar **eklenmez** — ne kadar popüler olursa olsun.
