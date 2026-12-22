<#
.SYNOPSIS
    KaanUtil Driver Manager - Windows 10/11 için güvenli sürücü analiz, onarım ve kurulum aracı.

.DESCRIPTION
    Windows sıfırlama / temiz kurulum sonrasında donanımı otomatik algılar, eksik veya problemli
    sürücüleri tespit eder ve yalnızca güvenilir kaynaklardan (öncelik sırasıyla: Windows Update API,
    Microsoft Update, donanım üreticisinin resmi sayfası - yalnızca bağlantı olarak -, kullanıcının
    sağladığı imzalı sürücü paketi) kurulum yapar.

    Tasarım kuralları:
      * "Her şeyi güncelle" mantığı yoktur; doğru çalışan cihazlara dokunulmaz.
      * Tarama (Scan / DryRun / Report / Verify) sistemi hiçbir şekilde değiştirmez.
      * Üretici EXE dosyaları asla otomatik indirilmez veya çalıştırılmaz.
      * İmzası doğrulanamayan paketler otomatik kurulmaz.
      * Otomatik yeniden başlatma yapılmaz; kullanıcı bilgilendirilir.
      * Defender, SmartScreen, Secure Boot, TPM, UAC ve Windows Update ayarlarına dokunulmaz.
      * PowerShell 5.1 ile uyumludur; PowerShell 7 için gerekli yerlerde yedek yollar vardır.

.PARAMETER Mode
    Scan, Repair, Install, Update, Verify, Report, DryRun, Unattended, Menu.
    Belirtilmezse etkileşimli oturumda Menu, aksi halde Scan kullanılır.

.PARAMETER Device
    Yalnızca adı veya InstanceId değeri bu metni içeren cihazları işler.

.PARAMETER Category
    Yalnızca belirtilen kategorileri işler (virgülle ayrılabilir), ör. "GPU,Network,Unknown".

.PARAMETER DryRun
    Hiçbir değişiklik yapmadan planı ve kararları gösterir.

.PARAMETER Unattended
    Soru sormadan çalışır (yalnızca problemli/eksik sürücüler, yalnızca güvenilir kaynaklar).

.PARAMETER Offline
    İnternet gerektiren işlemleri (Windows Update) atlar; yerel depo ve DriverStore kullanılır.

.PARAMETER DriversPath
    Yerel sürücü deposu. Varsayılan: KaanUtil kök klasöründeki Drivers\ (Chipset, GPU, Network, Audio,
    Storage alt klasörleri; bkz. Get-Help ..\scripts\driverguncelle.ps1 -Full). Script KaanUtil'in tools\ klasöründe değilse
    script klasöründeki .\Drivers kullanılır.

.PARAMETER UpdateTimeoutSec
    Windows Update sürücü aramasının en uzun süresi (saniye, 30-3600, varsayılan 300). Süre dolarsa
    arama bırakılır, Windows Update adımı atlanır ve yerel depo ile devam edilir.

.PARAMETER NoReboot
    Yeniden başlatma gerekse bile yalnızca bilgi verir (script zaten otomatik yeniden başlatmaz).

.PARAMETER Force
    İmzası doğrulanamayan yerel paket için kurulumu yalnızca etkileşimli, yazılı onayla mümkün kılar.

.PARAMETER ExportJson
    .\Reports\DriverReport-YYYYMMDD-HHMMSS.json raporu üretir.

.PARAMETER ExportHtml
    .\Reports\DriverReport-YYYYMMDD-HHMMSS.html raporu üretir.

.PARAMETER CreateRestorePoint
    Kurulum öncesinde soru sormadan geri yükleme noktası oluşturmayı dener.

.PARAMETER Resume
    Yeniden başlatma sonrası state dosyasını okuyup doğrulama taraması yapar.

.PARAMETER CleanDriverStore
    Opsiyonel DriverStore temizlik modülünü çalıştırır (yalnızca etkileşimli onayla; DryRun'da sadece rapor).
    Silinen her paket önce DriverStoreBackup\<zaman> altına dışa aktarılır; yedeği alınamayan paket silinmez.

.PARAMETER NoElevate
    Yönetici değilken otomatik yükseltme denemez. Okuma modları sınırlı yetkiyle çalışır.

.PARAMETER Elevated
    İç kullanım: yükseltilmiş yeniden başlatma işareti (sonsuz elevation döngüsünü engeller).

.EXAMPLE
    .\DriverManager.ps1 -Mode Scan -ExportJson
.EXAMPLE
    .\DriverManager.ps1 -Mode Repair -NoReboot
.EXAMPLE
    .\DriverManager.ps1 -Mode Install -DriversPath ".\Drivers"
.EXAMPLE
    .\DriverManager.ps1 -Mode DryRun -NoElevate
#>
[CmdletBinding()]
param(
    [ValidateSet('Scan', 'Repair', 'Install', 'Update', 'Verify', 'Report', 'DryRun', 'Unattended', 'Menu')]
    [string]$Mode,
    [string]$Device,
    [string]$Category,
    [switch]$DryRun,
    [switch]$Unattended,
    [switch]$Offline,
    [string]$DriversPath,
    [ValidateRange(30, 3600)]
    [int]$UpdateTimeoutSec = 300,
    [switch]$NoReboot,
    [switch]$Force,
    [switch]$ExportJson,
    [switch]$ExportHtml,
    [switch]$CreateRestorePoint,
    [switch]$Resume,
    [switch]$CleanDriverStore,
    [switch]$NoElevate,
    [switch]$Elevated
)

$script:DMEntryScriptPath = $PSCommandPath
if ([string]::IsNullOrEmpty($script:DMEntryScriptPath)) { $script:DMEntryScriptPath = $MyInvocation.MyCommand.Path }
$script:DMEntryBaseDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).ProviderPath }

$dmModulesDir = Join-Path $script:DMEntryBaseDir 'drivermanager'
if (Test-Path -LiteralPath $dmModulesDir -PathType Container) {
    # KAAN_DM_MODULES_BEGIN
    foreach ($dmModName in @('01-CoreAndHelpers.ps1', '02-HardwareAndInventory.ps1', '03-UpdateSources.ps1', '04-InstallAndState.ps1', '05-PresentationAndCli.ps1')) {
        $dmModPath = Join-Path $dmModulesDir $dmModName
        if (-not (Test-Path -LiteralPath $dmModPath -PathType Leaf)) {
            throw "DriverManager modulu bulunamadi: $dmModPath"
        }
        . $dmModPath
    }
    # KAAN_DM_MODULES_END
} else {
    throw "DriverManager modul klasoru bulunamadi: $dmModulesDir"
}

Start-DMDriverManager -Bound $PSBoundParameters
exit $script:ExitCode
