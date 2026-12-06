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

#region Script durumu ve sabitler

$script:ToolName = 'KaanUtil DriverManager'
$script:ToolVersion = '1.0.0'
$script:Inv = [System.Globalization.CultureInfo]::InvariantCulture
$script:RunStart = Get-Date
$script:RunStamp = $script:RunStart.ToString('yyyyMMdd-HHmmss', $script:Inv)
$script:ScriptPath = $PSCommandPath
if ([string]::IsNullOrEmpty($script:ScriptPath)) { $script:ScriptPath = $MyInvocation.MyCommand.Path }
if ($PSScriptRoot) { $script:BaseDir = $PSScriptRoot } else { $script:BaseDir = (Get-Location).ProviderPath }
$localAppData = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { $env:LOCALAPPDATA } else { [Environment]::GetFolderPath('LocalApplicationData') }
$script:DataDir = Join-Path $localAppData 'KaanUtil\DriverManager'
$script:LogDir = Join-Path $script:DataDir 'Logs'
$script:ReportDir = Join-Path $script:DataDir 'Reports'
$script:StateDir = Join-Path $script:DataDir 'State'
$script:StateFile = Join-Path $script:StateDir 'DriverManager-state.json'
$script:SettingsFile = Join-Path $script:StateDir 'DriverManager-settings.json'
$script:LogFile = $null
$script:Utf8Bom = New-Object System.Text.UTF8Encoding($true)
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:MsgAdmin = "PowerShell'i Yönetici olarak açın."
$script:ExitCode = 0
$script:SystemBuild = 0
$script:WUSession = $null
$script:WUSearchPs = $null
$script:Opt = @{}

# Tüm kimlik/metin haritaları kültürden bağımsız (Türkçe 'I' tuzağına karşı) OrdinalIgnoreCase kullanır.
$script:Cache = New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase)
$script:WUComMap = New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase)
$script:Results = New-Object System.Collections.ArrayList
$script:Stats = @{ Installed = 0; Updated = 0; Skipped = 0; Failed = 0; PendingVerify = 0; RebootRequired = $false }
$script:LastPlan = @()

$script:ModeNames = @('Scan', 'Repair', 'Install', 'Update', 'Verify', 'Report', 'DryRun', 'Unattended', 'Menu')
$script:Categories = @('Chipset', 'CPU', 'GPU', 'Network', 'Wi-Fi', 'Bluetooth', 'Audio', 'Storage', 'SATA', 'NVMe', 'USB', 'PCI', 'PCIe', 'SMBus', 'Intel MEI', 'Serial IO', 'Card Reader', 'Camera', 'Printer', 'HID', 'Monitor', 'System', 'Unknown')

$script:CategoryPriority = New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($pair in @(
        @('Chipset', 1), @('CPU', 1), @('SMBus', 2), @('Intel MEI', 2), @('Serial IO', 2), @('PCI', 2), @('PCIe', 2), @('Unknown', 2),
        @('Storage', 3), @('SATA', 3), @('NVMe', 3), @('Network', 4), @('Wi-Fi', 4), @('USB', 5), @('System', 5), @('GPU', 6),
        @('Audio', 7), @('Bluetooth', 8), @('Card Reader', 9), @('Camera', 9), @('HID', 9), @('Printer', 10), @('Monitor', 10))) {
    $script:CategoryPriority[$pair[0]] = $pair[1]
}

# PCI-SIG / USB-IF üretici kimlikleri (VEN_ / VID_)
$script:VendorIds = New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($pair in @(
        @('8086', 'Intel'), @('8087', 'Intel'), @('10DE', 'NVIDIA'), @('1002', 'AMD'), @('1022', 'AMD'), @('10EC', 'Realtek'), @('0BDA', 'Realtek'),
        @('1B21', 'ASMedia'), @('14C3', 'MediaTek'), @('0E8D', 'MediaTek'), @('17CB', 'Qualcomm'), @('5143', 'Qualcomm'), @('168C', 'Qualcomm Atheros'), @('0CF3', 'Qualcomm Atheros'),
        @('1969', 'Qualcomm Atheros'), @('14E4', 'Broadcom'), @('0A5C', 'Broadcom'), @('1B4B', 'Marvell'), @('1D6A', 'Marvell (Aquantia)'), @('1414', 'Microsoft'),
        @('045E', 'Microsoft'), @('1106', 'VIA'), @('144D', 'Samsung'), @('15B7', 'Western Digital / SanDisk'), @('1987', 'Phison'), @('126F', 'Silicon Motion'),
        @('1C5C', 'SK hynix'), @('1179', 'Toshiba / Kioxia'), @('1E0F', 'Kioxia'), @('2646', 'Kingston'), @('046D', 'Logitech'), @('1532', 'Razer'),
        @('1043', 'ASUS'), @('0B05', 'ASUS'), @('1462', 'MSI'), @('1458', 'Gigabyte'), @('1849', 'ASRock'), @('1217', 'O2 Micro'), @('1180', 'Ricoh'),
        @('104C', 'Texas Instruments'), @('1912', 'Renesas'), @('1033', 'Renesas (NEC)'), @('197B', 'JMicron'), @('048D', 'ITE'), @('0C45', 'Microdia'))) {
    $script:VendorIds[$pair[0]] = $pair[1]
}

# Yalnızca resmi üretici sayfaları (bağlantı olarak gösterilir, otomatik indirme yapılmaz)
$script:GpuVendorUrls = New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase)
$script:GpuVendorUrls['NVIDIA'] = 'https://www.nvidia.com/Download/index.aspx'
$script:GpuVendorUrls['AMD'] = 'https://www.amd.com/support'
$script:GpuVendorUrls['Intel'] = 'https://www.intel.com/content/www/us/en/support/detect.html'
$script:GpuVendorUrls['Qualcomm'] = 'https://www.qualcomm.com/support'

$script:BoardVendors = @(
    @{ Pattern = 'ASUS'; Name = 'ASUS'; Url = 'https://www.asus.com/support/' },
    @{ Pattern = 'Micro-Star|\bMSI\b'; Name = 'MSI'; Url = 'https://www.msi.com/support' },
    @{ Pattern = 'Gigabyte'; Name = 'Gigabyte'; Url = 'https://www.gigabyte.com/Support' },
    @{ Pattern = 'ASRock'; Name = 'ASRock'; Url = 'https://www.asrock.com/support/index.asp' },
    @{ Pattern = '\bDell\b'; Name = 'Dell'; Url = 'https://www.dell.com/support/home' },
    @{ Pattern = '^HP\b|Hewlett'; Name = 'HP'; Url = 'https://support.hp.com/drivers' },
    @{ Pattern = 'Lenovo'; Name = 'Lenovo'; Url = 'https://pcsupport.lenovo.com' },
    @{ Pattern = '\bAcer\b'; Name = 'Acer'; Url = 'https://www.acer.com/support' },
    @{ Pattern = 'Monster'; Name = 'Monster'; Url = 'https://www.monsternotebook.com.tr/suruculer/' },
    @{ Pattern = 'Casper|Excalibur'; Name = 'Casper'; Url = 'https://www.casper.com.tr/destek' },
    @{ Pattern = 'Samsung'; Name = 'Samsung'; Url = 'https://www.samsung.com/support/' },
    @{ Pattern = 'Huawei'; Name = 'Huawei'; Url = 'https://consumer.huawei.com/en/support/' },
    @{ Pattern = 'Razer'; Name = 'Razer'; Url = 'https://mysupport.razer.com/' },
    @{ Pattern = 'Framework'; Name = 'Framework'; Url = 'https://knowledgebase.frame.work/' },
    @{ Pattern = 'BIOSTAR'; Name = 'BIOSTAR'; Url = 'https://www.biostar.com.tw/app/en/support/download.php' },
    @{ Pattern = '\bLG\b|LG Electronics'; Name = 'LG'; Url = 'https://www.lg.com/support/software-firmware' },
    @{ Pattern = 'Dynabook|Toshiba'; Name = 'Dynabook'; Url = 'https://support.dynabook.com/' }
)

# DriverStore temizliğinde asla kaldırılmayacak kritik sınıflar (GUID; dil bağımsız)
$script:ProtectedClassGuids = @(
    '{4D36E97D-E325-11CE-BFC1-08002BE10318}', # System (chipset)
    '{4D36E97B-E325-11CE-BFC1-08002BE10318}', # SCSIAdapter (storage)
    '{4D36E96A-E325-11CE-BFC1-08002BE10318}', # HDC (SATA/IDE)
    '{4D36E967-E325-11CE-BFC1-08002BE10318}', # DiskDrive
    '{71A27CDD-812A-11D0-BEC7-08002BE2092F}', # Volume
    '{4D36E972-E325-11CE-BFC1-08002BE10318}', # Net
    '{50127DC3-0F36-415E-A6CC-4CB3BE910B65}', # Processor
    '{36FC9E60-C465-11CF-8056-444553540000}', # USB
    '{F2E7DD72-6468-4E36-B6F1-6488F42C1B52}', # Firmware
    '{4D36E966-E325-11CE-BFC1-08002BE10318}', # Computer
    '{D94EE5D8-D189-4994-83D2-F68D7D41B0E6}', # SecurityDevices (TPM)
    '{4D36E96B-E325-11CE-BFC1-08002BE10318}', # Keyboard
    '{4D36E96F-E325-11CE-BFC1-08002BE10318}'  # Mouse
)

# Geçici (tekrar denenebilir) Windows Update / WinHTTP HRESULT değerleri
$script:TransientHResults = @('8024402C', '8024401C', '80244022', '80244021', '8024401F', '80244010', '80240016', '8024001E', '80072EE2', '80072EE7', '80072EFD', '80072EFE', '80072EFF')

#endregion

#region Temel yardımcılar (kültürden bağımsız karşılaştırma ve dönüştürme)

function Test-DMMatch {
    # Regex eşleşmesi: IgnoreCase + CultureInvariant (tr-TR 'I/ı' tuzağını önler)
    param([AllowNull()][string]$Text, [Parameter(Mandatory = $true)][string]$Pattern)
    if ([string]::IsNullOrEmpty($Text)) { return $false }
    $opts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    return [System.Text.RegularExpressions.Regex]::IsMatch($Text, $Pattern, $opts)
}

function Test-DMEqual {
    param([AllowNull()][string]$A, [AllowNull()][string]$B)
    return [string]::Equals($A, $B, [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-DMContains {
    param([AllowNull()][string]$Text, [AllowNull()][string]$Value)
    if ([string]::IsNullOrEmpty($Text) -or [string]::IsNullOrEmpty($Value)) { return $false }
    return ($Text.IndexOf($Value, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
}

function New-DMMap {
    return (New-Object System.Collections.Hashtable ([System.StringComparer]::OrdinalIgnoreCase))
}

function ConvertTo-DMUpper {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { return '' }
    return $Text.Trim().ToUpperInvariant()
}

function ConvertTo-DMInt {
    param($Value, [int]$Default = 0)
    if ($null -eq $Value) { return $Default }
    try {
        if ($Value -is [enum]) { return [int]$Value }
        if ($Value -is [int] -or $Value -is [uint32] -or $Value -is [long] -or $Value -is [uint16] -or $Value -is [byte] -or $Value -is [int16]) { return [int]$Value }
    } catch { return $Default }
    $n = 0
    if ([int]::TryParse(([string]$Value).Trim(), [System.Globalization.NumberStyles]::Integer, $script:Inv, [ref]$n)) { return $n }
    return $Default
}

function Get-DMCanonical {
    # Değeri listedeki kanonik yazımına çevirir (OrdinalIgnoreCase).
    param([string]$Value, [string[]]$List)
    foreach ($item in $List) { if (Test-DMEqual $item $Value) { return $item } }
    return $null
}

function Get-DMProp {
    # İlk dolu özelliği döndürür; özelliği olmayan nesnelerde hata üretmez.
    param($InputObject, [string[]]$Name)
    if ($null -eq $InputObject) { return $null }
    foreach ($n in $Name) {
        $p = $InputObject.PSObject.Properties[$n]
        if ($null -ne $p -and $null -ne $p.Value) {
            if ($p.Value -is [string] -and $p.Value.Length -eq 0) { continue }
            return $p.Value
        }
    }
    return $null
}

function ConvertTo-DMVersion {
    param([AllowNull()][string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $m = [regex]::Match($Text, '\d+(\.\d+){1,3}')
    if (-not $m.Success) { return $null }
    $nums = New-Object System.Collections.Generic.List[string]
    foreach ($part in $m.Value.Split('.')) {
        $v = 0L
        if (-not [long]::TryParse($part, [ref]$v)) { return $null }
        if ($v -gt [int]::MaxValue) { $v = [int]::MaxValue }
        $nums.Add(([int]$v).ToString($script:Inv))
    }
    while ($nums.Count -lt 4) { $nums.Add('0') }
    $ver = $null
    if ([version]::TryParse(($nums -join '.'), [ref]$ver)) { return $ver }
    return $null
}

function Compare-DMVersion {
    # >0: Left daha yeni, 0: eşit, <0: Left daha eski, $null: karşılaştırılamaz
    param([AllowNull()][string]$Left, [AllowNull()][string]$Right)
    $l = ConvertTo-DMVersion $Left
    $r = ConvertTo-DMVersion $Right
    if ($null -eq $l -or $null -eq $r) { return $null }
    return $l.CompareTo($r)
}

function ConvertFrom-DMWmiDate {
    param([AllowNull()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $null }
    try { return [System.Management.ManagementDateTimeConverter]::ToDateTime($Text) } catch { Write-Verbose 'WMI tarihi dönüştürülemedi; ilk 14 hane deneniyor.' }
    $m = [regex]::Match($Text, '^(\d{14})')
    if ($m.Success) {
        $dt = [datetime]::MinValue
        if ([datetime]::TryParseExact($m.Groups[1].Value, 'yyyyMMddHHmmss', $script:Inv, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$dt)) { return $dt }
    }
    return $null
}

function Format-DMDate {
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd', $script:Inv) }
    $s = [string]$Value
    if ([regex]::IsMatch($s, '^\d{14}')) {
        $dt = ConvertFrom-DMWmiDate $s
        if ($null -ne $dt) { return $dt.ToString('yyyy-MM-dd', $script:Inv) }
    }
    return $s
}

function Format-DMDateTime {
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd HH:mm:ss', $script:Inv) }
    return [string]$Value
}

function ConvertTo-DMLogField {
    param($Value)
    if ($null -eq $Value) { return '' }
    $s = [string]$Value
    $s = [regex]::Replace($s, '[\r\n\t]+', ' ')
    return $s.Replace('|', '/').Trim()
}

function ConvertTo-DMHtml {
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [System.Array]) { $Value = (@($Value) | ForEach-Object { [string]$_ }) -join ', ' }
    return [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

function Limit-DMText {
    param([AllowNull()][string]$Text, [int]$Max = 50)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    if ($Text.Length -le $Max) { return $Text }
    return ($Text.Substring(0, $Max - 3) + '...')
}

function ConvertTo-DMCategoryKey {
    param([AllowNull()][string]$Text)
    if ($null -eq $Text) { return '' }
    return ([regex]::Replace($Text, '[^A-Za-z0-9]', '')).ToUpperInvariant()
}

function Get-DMOsArch {
    $a = [string]$env:PROCESSOR_ARCHITEW6432
    if ([string]::IsNullOrEmpty($a)) { $a = [string]$env:PROCESSOR_ARCHITECTURE }
    $a = $a.ToUpperInvariant()
    if ($a -ceq 'ARM64') { return 'ARM64' }
    if ($a -ceq 'AMD64') { return 'AMD64' }
    if ([Environment]::Is64BitOperatingSystem) { return 'AMD64' }
    return 'X86'
}

#endregion

#region Konsol, log ve kullanıcı etkileşimi

function Initialize-DMLog {
    try {
        if (-not (Test-Path -LiteralPath $script:LogDir -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $script:LogDir -Force -ErrorAction Stop
        }
        $script:LogFile = Join-Path $script:LogDir ('DriverManager-' + $script:RunStamp + '.log')
        $header = 'Timestamp|Level|Action|Device|Driver|Version|Source|Result|Error' + [Environment]::NewLine
        [System.IO.File]::WriteAllText($script:LogFile, $header, $script:Utf8Bom)
    } catch {
        $script:LogFile = $null
        Write-Warning ('Log dosyası oluşturulamadı: ' + $_.Exception.Message)
    }
}

function Write-DMLog {
    # Log satırı: Timestamp|Level|Action|Device|Driver|Version|Source|Result|Error
    param(
        [ValidateSet('Info', 'Warning', 'Error', 'Critical')][string]$Level = 'Info',
        [string]$Action = '',
        [string]$DeviceName = '',
        [string]$Driver = '',
        [string]$Version = '',
        [string]$Source = '',
        [string]$Result = '',
        [string]$ErrorText = '',
        [switch]$Quiet
    )
    $ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $script:Inv)
    $fields = @($ts, $Level, $Action, $DeviceName, $Driver, $Version, $Source, $Result, $ErrorText) | ForEach-Object { ConvertTo-DMLogField $_ }
    $line = $fields -join '|'
    if ($script:LogFile) {
        try { [System.IO.File]::AppendAllText($script:LogFile, $line + [Environment]::NewLine, $script:Utf8NoBom) } catch { Write-Verbose ('Log yazılamadı: ' + $_.Exception.Message) }
    }
    Write-Verbose $line
    if (-not $Quiet) {
        $msg = $Action
        if ($DeviceName) { $msg += ' | ' + $DeviceName }
        if ($Result) { $msg += ' | ' + $Result }
        if ($ErrorText) { $msg += ' | ' + $ErrorText }
        switch -CaseSensitive ($Level) {
            'Warning' { Write-Host ('  [UYARI] ' + $msg) -ForegroundColor Yellow }
            'Error' { Write-Host ('  [HATA] ' + $msg) -ForegroundColor Red }
            'Critical' { Write-Host ('  [KRİTİK] ' + $msg) -ForegroundColor Magenta }
        }
    }
}

function Write-DMOut {
    param([string]$Text = '', [string]$Style = 'Normal')
    $color = 'Gray'
    switch -CaseSensitive ($Style) {
        'Info' { $color = 'Cyan' }
        'Good' { $color = 'Green' }
        'Warn' { $color = 'Yellow' }
        'Bad' { $color = 'Red' }
        'Head' { $color = 'White' }
        'Dim' { $color = 'DarkGray' }
    }
    Write-Host $Text -ForegroundColor $color
}

function Write-DMSection {
    param([string]$Title)
    Write-Host ''
    Write-Host ('=' * 64) -ForegroundColor Cyan
    Write-Host (' ' + $Title) -ForegroundColor Cyan
    Write-Host ('=' * 64) -ForegroundColor Cyan
}

function Write-DMTable {
    param([object[]]$Rows, [string[]]$Property)
    if ($null -eq $Rows -or $Rows.Count -eq 0) { Write-DMOut '  (kayıt yok)' 'Dim'; return }
    $text = ($Rows | Select-Object -Property $Property | Format-Table -AutoSize -Wrap | Out-String -Width 240)
    Write-Host $text.TrimEnd()
}

function Test-DMInteractive {
    if (-not [Environment]::UserInteractive) { return $false }
    foreach ($cmdArg in [Environment]::GetCommandLineArgs()) {
        if (Test-DMMatch $cmdArg '^-NonI') { return $false }
    }
    try { if ([Console]::IsInputRedirected) { return $false } } catch { Write-Verbose 'Console.IsInputRedirected okunamadı.' }
    return $true
}

function Read-DMYesNo {
    param([string]$Prompt, [bool]$Default = $false)
    if (-not $script:Opt.Interactive) { return $Default }
    $suffix = ' [e/H]'
    if ($Default) { $suffix = ' [E/h]' }
    while ($true) {
        $answer = Read-Host ($Prompt + $suffix)
        if ([string]::IsNullOrWhiteSpace($answer)) { return $Default }
        $a = $answer.Trim().ToUpperInvariant()
        if ($a -ceq 'E' -or $a -ceq 'EVET' -or $a -ceq 'Y' -or $a -ceq 'YES') { return $true }
        if ($a -ceq 'H' -or $a -ceq 'HAYIR' -or $a -ceq 'N' -or $a -ceq 'NO') { return $false }
        Write-DMOut '  Lütfen E (evet) veya H (hayır) girin.' 'Warn'
    }
}

function Read-DMTypedConfirm {
    param([string]$Prompt, [string]$Word = 'EVET')
    if (-not $script:Opt.Interactive) { return $false }
    $answer = Read-Host ($Prompt + " (onay için '" + $Word + "' yazın)")
    if ($null -eq $answer) { return $false }
    return ($answer.Trim().ToUpperInvariant() -ceq $Word)
}

function Wait-DMKey {
    if ($script:Opt.Interactive) { $null = Read-Host 'Devam etmek için Enter' }
}

#endregion

#region Yetki ve yükseltme

function Test-DMAdmin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Get-DMElevationArguments {
    param([hashtable]$BoundParameters, [string]$ResolvedMode)
    $list = New-Object System.Collections.Generic.List[string]
    $list.Add('-NoProfile')
    $list.Add('-ExecutionPolicy')
    $list.Add('Bypass')
    $list.Add('-File')
    $list.Add('"' + $script:ScriptPath + '"')
    $list.Add('-Mode')
    $list.Add($ResolvedMode)
    foreach ($key in @($BoundParameters.Keys)) {
        if ((Test-DMEqual $key 'Mode') -or (Test-DMEqual $key 'Elevated') -or (Test-DMEqual $key 'NoElevate')) { continue }
        $value = $BoundParameters[$key]
        if ($value -is [System.Management.Automation.SwitchParameter]) {
            if ($value.IsPresent) { $list.Add('-' + $key) }
            continue
        }
        if ($value -is [bool]) {
            if ($value) { $list.Add('-' + $key) }
            continue
        }
        $text = [string]$value
        if (Test-DMEqual $key 'DriversPath') { $text = $script:Opt.DriversPath }
        $text = $text.Replace('"', '').TrimEnd('\')
        $list.Add('-' + $key)
        $list.Add('"' + $text + '"')
    }
    $list.Add('-Elevated')
    return $list.ToArray()
}

function Invoke-DMElevation {
    param([hashtable]$BoundParameters, [string]$ResolvedMode)
    $exe = $null
    try { $exe = (Get-Process -Id $PID -ErrorAction Stop).Path } catch { $exe = $null }
    if ([string]::IsNullOrEmpty($exe) -or -not (Test-DMMatch ([System.IO.Path]::GetFileName($exe)) '^(powershell|pwsh)\.exe$')) {
        $exe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    }
    $argLine = (Get-DMElevationArguments -BoundParameters $BoundParameters -ResolvedMode $ResolvedMode) -join ' '
    try {
        Write-Host 'Yönetici yetkisi isteniyor (UAC)...' -ForegroundColor Cyan
        $null = Start-Process -FilePath $exe -ArgumentList $argLine -Verb RunAs -ErrorAction Stop
        return $true
    } catch {
        Write-Host ('Yükseltme başarısız veya reddedildi: ' + $_.Exception.Message) -ForegroundColor Red
        return $false
    }
}

#endregion

#region Retry ve hata sınıflandırma

function Test-DMTransientError {
    param([System.Exception]$Exception)
    $ex = $Exception
    while ($null -ne $ex) {
        if ($ex -is [System.TimeoutException] -or $ex -is [System.Net.WebException]) { return $true }
        $hex = ('{0:X8}' -f $ex.HResult)
        if ($script:TransientHResults -contains $hex) { return $true }
        $ex = $ex.InnerException
    }
    return $false
}

function Get-DMHResultText {
    param([System.Exception]$Exception)
    $ex = $Exception
    while ($null -ne $ex) {
        if ($ex -is [System.Runtime.InteropServices.COMException]) { return ('0x{0:X8}' -f $ex.HResult) }
        $ex = $ex.InnerException
    }
    if ($null -ne $Exception) { return ('0x{0:X8}' -f $Exception.HResult) }
    return ''
}

function Invoke-DMWithRetry {
    # Geçici İnternet/Windows Update hataları için en fazla 3 deneme (5 sn, 15 sn bekleme). Sonsuz retry yok.
    param(
        [Parameter(Mandatory = $true)][scriptblock]$ScriptBlock,
        [string]$Action = 'Operation',
        [string]$DeviceName = '',
        [int]$MaxAttempts = 3
    )
    $retryDelays = @(5, 15)
    for ($retryAttempt = 1; $retryAttempt -le $MaxAttempts; $retryAttempt++) {
        try {
            Write-DMLog -Level Info -Action $Action -DeviceName $DeviceName -Result ('Attempt {0}/{1}' -f $retryAttempt, $MaxAttempts) -Quiet
            return (& $ScriptBlock)
        } catch {
            $retryErr = $_.Exception
            $isTransient = Test-DMTransientError -Exception $retryErr
            if ((-not $isTransient) -or $retryAttempt -ge $MaxAttempts) {
                Write-DMLog -Level Error -Action $Action -DeviceName $DeviceName -Result ('Attempt {0}/{1} başarısız' -f $retryAttempt, $MaxAttempts) -ErrorText ((Get-DMHResultText $retryErr) + ' ' + $retryErr.Message) -Quiet
                throw
            }
            $retryWait = $retryDelays[[Math]::Min($retryAttempt - 1, $retryDelays.Count - 1)]
            Write-DMLog -Level Warning -Action $Action -DeviceName $DeviceName -Result ('Attempt {0}/{1} geçici hata; {2} sn sonra tekrar denenecek' -f $retryAttempt, $MaxAttempts, $retryWait) -ErrorText ((Get-DMHResultText $retryErr) + ' ' + $retryErr.Message)
            Start-Sleep -Seconds $retryWait
        }
    }
}

#endregion

#region Önbellekli sorgular (WMI/CIM)

function Get-DMCim {
    # Her CIM sorgusu çalıştırma başına bir kez yapılır; -Refresh yalnızca kurulum sonrası doğrulamada kullanılır.
    param(
        [Parameter(Mandatory = $true)][string]$ClassName,
        [string]$Namespace = 'root/cimv2',
        [string]$Filter = '',
        [switch]$Refresh
    )
    $key = 'CIM|' + $Namespace + '|' + $ClassName + '|' + $Filter
    if ((-not $Refresh) -and $script:Cache.ContainsKey($key)) { return $script:Cache[$key] }
    $result = @()
    try {
        $cimArgs = @{ ClassName = $ClassName; Namespace = $Namespace; ErrorAction = 'Stop' }
        if ($Filter) { $cimArgs['Filter'] = $Filter }
        $result = @(Get-CimInstance @cimArgs)
    } catch {
        Write-DMLog -Level Info -Action 'CimQuery' -DeviceName $ClassName -Result 'Get-CimInstance başarısız' -ErrorText $_.Exception.Message -Quiet
        $result = @()
    }
    $script:Cache[$key] = $result
    return $result
}

function Clear-DMDeviceCache {
    foreach ($k in @($script:Cache.Keys)) {
        if ((Test-DMMatch $k 'Win32_PnPEntity|Win32_PnPSignedDriver') -or (Test-DMEqual $k 'RawDevices') -or (Test-DMEqual $k 'SignedDriverMap') -or (Test-DMEqual $k 'Inventory') -or (Test-DMEqual $k 'GpuReport') -or (Test-DMEqual $k 'IntelReport') -or (Test-DMEqual $k 'OfflineMatches') -or (Test-DMEqual $k 'DriverStore') -or (Test-DMEqual $k 'DriverStoreAnalysis') -or (Test-DMEqual $k 'PendingRebootSystem')) {
            $script:Cache.Remove($k)
        }
    }
}

#endregion

#region Sistem bilgisi (OS, PS, CPU, RAM, anakart, BIOS, disk)

function Get-DMSystemInfo {
    if ($script:Cache.ContainsKey('SystemInfo')) { return $script:Cache['SystemInfo'] }
    $os = @(Get-DMCim -ClassName 'Win32_OperatingSystem') | Select-Object -First 1
    $cs = @(Get-DMCim -ClassName 'Win32_ComputerSystem') | Select-Object -First 1
    $cpus = @(Get-DMCim -ClassName 'Win32_Processor')
    $board = @(Get-DMCim -ClassName 'Win32_BaseBoard') | Select-Object -First 1
    $bios = @(Get-DMCim -ClassName 'Win32_BIOS') | Select-Object -First 1
    $mem = @(Get-DMCim -ClassName 'Win32_PhysicalMemory')
    $cv = $null
    try { $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop } catch { $cv = $null }

    $build = ConvertTo-DMInt (Get-DMProp $os 'BuildNumber')
    if ($build -eq 0 -and $cv) { $build = ConvertTo-DMInt (Get-DMProp $cv 'CurrentBuildNumber', 'CurrentBuild') }
    $family = 'Windows 10'
    if ($build -ge 22000) { $family = 'Windows 11' } elseif ($build -gt 0 -and $build -lt 10240) { $family = 'Desteklenmeyen Windows sürümü' }

    $ramBytes = 0.0
    foreach ($m in $mem) { try { $ramBytes += [double](Get-DMProp $m 'Capacity') } catch { Write-Verbose 'RAM kapasitesi okunamadı.' } }
    if ($ramBytes -le 0) { try { $ramBytes = [double](Get-DMProp $cs 'TotalPhysicalMemory') } catch { $ramBytes = 0 } }

    $cpuNames = @()
    $cores = 0
    $threads = 0
    $cpuVendor = ''
    foreach ($c in $cpus) {
        $cpuNames += ([string](Get-DMProp $c 'Name')).Trim()
        $cores += ConvertTo-DMInt (Get-DMProp $c 'NumberOfCores')
        $threads += ConvertTo-DMInt (Get-DMProp $c 'NumberOfLogicalProcessors')
        if (-not $cpuVendor) { $cpuVendor = [string](Get-DMProp $c 'Manufacturer') }
    }

    $disks = @()
    $pd = @(Get-DMCim -Namespace 'root/Microsoft/Windows/Storage' -ClassName 'MSFT_PhysicalDisk')
    if ($pd.Count -gt 0) {
        foreach ($d in $pd) {
            $bus = ConvertTo-DMInt (Get-DMProp $d 'BusType')
            $busName = switch ($bus) { 3 { 'ATA' } 7 { 'USB' } 8 { 'RAID' } 10 { 'SAS' } 11 { 'SATA' } 12 { 'SD' } 17 { 'NVMe' } default { 'Bus ' + $bus } }
            $media = ConvertTo-DMInt (Get-DMProp $d 'MediaType')
            $mediaName = switch ($media) { 3 { 'HDD' } 4 { 'SSD' } 5 { 'SCM' } default { '' } }
            $sizeGb = 0
            try { $sizeGb = [math]::Round(([double](Get-DMProp $d 'Size')) / 1GB, 0) } catch { $sizeGb = 0 }
            $disks += ('{0} ({1} GB, {2} {3})' -f ([string](Get-DMProp $d 'FriendlyName')).Trim(), $sizeGb, $busName, $mediaName).Trim()
        }
    } else {
        foreach ($d in @(Get-DMCim -ClassName 'Win32_DiskDrive')) {
            $sizeGb = 0
            try { $sizeGb = [math]::Round(([double](Get-DMProp $d 'Size')) / 1GB, 0) } catch { $sizeGb = 0 }
            $disks += ('{0} ({1} GB, {2})' -f ([string](Get-DMProp $d 'Model')).Trim(), $sizeGb, [string](Get-DMProp $d 'InterfaceType'))
        }
    }

    $lastBoot = Get-DMProp $os 'LastBootUpTime'
    if ($lastBoot -isnot [datetime]) { $lastBoot = ConvertFrom-DMWmiDate ([string]$lastBoot) }

    $info = [pscustomobject]@{
        ComputerName       = [string]$env:COMPUTERNAME
        OSName             = ([string](Get-DMProp $os 'Caption')).Trim()
        OSFamily           = $family
        OSVersion          = [string](Get-DMProp $os 'Version')
        Build              = $build
        UBR                = (ConvertTo-DMInt (Get-DMProp $cv 'UBR'))
        DisplayVersion     = [string](Get-DMProp $cv 'DisplayVersion', 'ReleaseId')
        Architecture       = (Get-DMOsArch)
        PSVersion          = $PSVersionTable.PSVersion.ToString()
        PSEdition          = [string]$PSVersionTable.PSEdition
        IsAdmin            = [bool]$script:Opt.IsAdmin
        CPU                = ($cpuNames -join ' | ')
        CPUManufacturer    = $cpuVendor
        Cores              = $cores
        Threads            = $threads
        RAMGB              = [math]::Round($ramBytes / 1GB, 1)
        SystemManufacturer = ([string](Get-DMProp $cs 'Manufacturer')).Trim()
        SystemModel        = ([string](Get-DMProp $cs 'Model')).Trim()
        BoardManufacturer  = ([string](Get-DMProp $board 'Manufacturer')).Trim()
        BoardProduct       = ([string](Get-DMProp $board 'Product')).Trim()
        BoardVersion       = ([string](Get-DMProp $board 'Version')).Trim()
        BIOSManufacturer   = ([string](Get-DMProp $bios 'Manufacturer')).Trim()
        BIOSVersion        = ([string](Get-DMProp $bios 'SMBIOSBIOSVersion', 'Version')).Trim()
        BIOSDate           = (Format-DMDate (Get-DMProp $bios 'ReleaseDate'))
        Disks              = [string[]]$disks
        LastBoot           = (Format-DMDateTime $lastBoot)
    }
    $script:Cache['LastBootValue'] = $lastBoot
    $script:SystemBuild = $build
    $script:Cache['SystemInfo'] = $info
    return $info
}

function Get-DMBoardSupport {
    if ($script:Cache.ContainsKey('BoardSupport')) { return $script:Cache['BoardSupport'] }
    $si = Get-DMSystemInfo
    $result = [pscustomobject]@{ Vendor = ''; Url = ''; Board = ($si.BoardManufacturer + ' ' + $si.BoardProduct).Trim(); Model = ($si.SystemManufacturer + ' ' + $si.SystemModel).Trim(); Note = '' }
    foreach ($candidate in @($si.BoardManufacturer, $si.SystemManufacturer)) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        foreach ($bv in $script:BoardVendors) {
            if (Test-DMMatch $candidate $bv.Pattern) {
                $result.Vendor = $bv.Name
                $result.Url = $bv.Url
                break
            }
        }
        if ($result.Vendor) { break }
    }
    if ($result.Vendor) {
        $result.Note = 'Chipset / LAN / ses sürücüleri için resmi destek sayfasında modelinizi seçin. Otomatik indirme yapılmaz.'
    } else {
        $result.Note = 'Üretici tanınmadı; anakart/PC üreticisinin resmi destek sayfasını kullanın. Otomatik indirme yapılmaz.'
    }
    $script:Cache['BoardSupport'] = $result
    return $result
}

#endregion

#region İnternet ve Windows Update hizmeti

function Test-DMTcpPort {
    param([string]$HostName, [int]$Port = 443, [int]$TimeoutMs = 3000)
    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect($HostName, $Port, $null, $null)
        $ok = $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)
        if (-not $ok) { return $false }
        try { $client.EndConnect($iar) } catch { return $false }
        return [bool]$client.Connected
    } catch {
        return $false
    } finally {
        if ($null -ne $client) { try { $client.Close() } catch { Write-Verbose 'TcpClient kapatılamadı.' } }
    }
}

function Test-DMInternet {
    if ($script:Cache.ContainsKey('Internet')) { return $script:Cache['Internet'] }
    $r = [pscustomobject]@{ Online = $false; Method = ''; Detail = '' }
    if ($script:Opt.Offline) {
        $r.Detail = 'Offline mod seçildi; internet kontrolü yapılmadı.'
    } else {
        $target = 'www.catalog.update.microsoft.com'
        if (Test-DMTcpPort -HostName $target -Port 443 -TimeoutMs 3000) {
            $r.Online = $true; $r.Method = 'TcpClient'; $r.Detail = $target + ':443 erişilebilir'
        } elseif (Test-DMTcpPort -HostName 'www.microsoft.com' -Port 443 -TimeoutMs 3000) {
            $r.Online = $true; $r.Method = 'TcpClient'; $r.Detail = 'www.microsoft.com:443 erişilebilir (katalog hızlı yanıt vermedi)'
        } elseif (Get-Command -Name 'Test-NetConnection' -ErrorAction SilentlyContinue) {
            $oldProgress = $ProgressPreference
            try {
                $ProgressPreference = 'SilentlyContinue'
                $ok = Test-NetConnection -ComputerName $target -Port 443 -InformationLevel Quiet -WarningAction SilentlyContinue -ErrorAction Stop
                if ($ok) { $r.Online = $true; $r.Method = 'Test-NetConnection'; $r.Detail = $target + ':443 erişilebilir' }
                else { $r.Detail = 'Microsoft Update sunucularına erişilemiyor' }
            } catch {
                $r.Detail = 'Test-NetConnection başarısız: ' + $_.Exception.Message
            } finally {
                $ProgressPreference = $oldProgress
            }
        } else {
            $r.Detail = 'Microsoft Update sunucularına erişilemiyor'
        }
    }
    $level = 'Info'
    if (-not $r.Online -and -not $script:Opt.Offline) { $level = 'Warning' }
    Write-DMLog -Level $level -Action 'Internet' -Source $r.Method -Result $r.Detail -Quiet
    $script:Cache['Internet'] = $r
    return $r
}

function Get-DMWindowsUpdateServiceState {
    $svc = @(Get-DMCim -ClassName 'Win32_Service' -Filter "Name='wuauserv'") | Select-Object -First 1
    return [pscustomobject]@{ StartMode = [string](Get-DMProp $svc 'StartMode'); State = [string](Get-DMProp $svc 'State') }
}

function Test-DMPendingReboot {
    $reasons = New-Object System.Collections.Generic.List[string]
    if ($script:Cache.ContainsKey('PendingRebootSystem')) {
        foreach ($x in @($script:Cache['PendingRebootSystem'])) { $reasons.Add($x) }
    } else {
        $sys = New-Object System.Collections.Generic.List[string]
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $sys.Add('ComponentBasedServicing') }
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $sys.Add('WindowsUpdate') }
        try {
            $wuSys = New-Object -ComObject 'Microsoft.Update.SystemInfo' -ErrorAction Stop
            if ($wuSys.RebootRequired) { if (-not $sys.Contains('WindowsUpdate')) { $sys.Add('WindowsUpdate') } }
        } catch { Write-Verbose 'Microsoft.Update.SystemInfo okunamadı.' }
        $script:Cache['PendingRebootSystem'] = $sys.ToArray()
        foreach ($x in $sys) { $reasons.Add($x) }
    }
    if ($script:Stats.RebootRequired) { $reasons.Add('DriverManager') }
    return [pscustomobject]@{ Pending = ($reasons.Count -gt 0); Reasons = $reasons.ToArray() }
}

#endregion

#region PnP cihaz envanteri ve sınıflandırma

function Get-DMRawDevices {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('RawDevices')) { return $script:Cache['RawDevices'] }
    $list = @()
    $src = 'Get-PnpDevice'
    if (Get-Command -Name 'Get-PnpDevice' -ErrorAction SilentlyContinue) {
        try { $list = @(Get-PnpDevice -PresentOnly -ErrorAction Stop) }
        catch {
            Write-DMLog -Level Warning -Action 'PnpScan' -Result 'Get-PnpDevice başarısız; Win32_PnPEntity kullanılacak' -ErrorText $_.Exception.Message
            $list = @()
        }
    }
    if ($list.Count -eq 0) {
        $src = 'Win32_PnPEntity'
        $list = @(Get-DMCim -ClassName 'Win32_PnPEntity' -Refresh:$Refresh)
    }
    $script:Cache['RawDevicesSource'] = $src
    $script:Cache['RawDevices'] = $list
    return $list
}

function Get-DMSignedDriverMap {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('SignedDriverMap')) { return $script:Cache['SignedDriverMap'] }
    $map = New-DMMap
    foreach ($d in @(Get-DMCim -ClassName 'Win32_PnPSignedDriver' -Refresh:$Refresh)) {
        $id = ConvertTo-DMUpper ([string](Get-DMProp $d 'DeviceID'))
        if ($id.Length -eq 0 -or $map.ContainsKey($id)) { continue }
        $signed = $null
        $sp = $d.PSObject.Properties['IsSigned']
        if ($null -ne $sp -and $null -ne $sp.Value) { $signed = [bool]$sp.Value }
        $map[$id] = [pscustomobject]@{
            DriverVersion = [string](Get-DMProp $d 'DriverVersion')
            Provider      = [string](Get-DMProp $d 'DriverProviderName')
            DriverDate    = (Format-DMDate (Get-DMProp $d 'DriverDate'))
            InfName       = [string](Get-DMProp $d 'InfName')
            IsSigned      = $signed
            Signer        = [string](Get-DMProp $d 'Signer')
        }
    }
    $script:Cache['SignedDriverMap'] = $map
    return $map
}

function Get-DMDeviceIdLists {
    param($RawDevice, [string]$InstanceId)
    $hw = New-Object System.Collections.Generic.List[string]
    $cp = New-Object System.Collections.Generic.List[string]
    foreach ($x in @(Get-DMProp $RawDevice 'HardwareID')) { if ($x) { $hw.Add((ConvertTo-DMUpper ([string]$x))) } }
    foreach ($x in @(Get-DMProp $RawDevice 'CompatibleID')) { if ($x) { $cp.Add((ConvertTo-DMUpper ([string]$x))) } }
    if ($hw.Count -eq 0 -and $InstanceId -and (Get-Command -Name 'Get-PnpDeviceProperty' -ErrorAction SilentlyContinue)) {
        try {
            $props = @(Get-PnpDeviceProperty -InstanceId $InstanceId -KeyName 'DEVPKEY_Device_HardwareIds', 'DEVPKEY_Device_CompatibleIds' -ErrorAction Stop)
            foreach ($p in $props) {
                $isHw = Test-DMEqual ([string]$p.KeyName) 'DEVPKEY_Device_HardwareIds'
                foreach ($x in @($p.Data)) {
                    if (-not $x) { continue }
                    if ($isHw) { $hw.Add((ConvertTo-DMUpper ([string]$x))) } else { $cp.Add((ConvertTo-DMUpper ([string]$x))) }
                }
            }
        } catch {
            Write-DMLog -Level Info -Action 'PnpProperty' -DeviceName $InstanceId -Result 'HardwareIds okunamadı' -ErrorText $_.Exception.Message -Quiet
        }
    }
    return [pscustomobject]@{ HardwareIds = $hw.ToArray(); CompatibleIds = $cp.ToArray() }
}

function Get-DMVendorInfo {
    param([string[]]$Ids, [string]$Manufacturer, [string]$InstanceId)
    $all = @($Ids) + @($InstanceId)
    $vid = ''
    foreach ($id in $all) {
        if ([string]::IsNullOrEmpty($id)) { continue }
        $m = [regex]::Match($id, '(?:VEN|VID)_([0-9A-Fa-f]{4})')
        if ($m.Success) { $vid = $m.Groups[1].Value.ToUpperInvariant(); break }
    }
    $name = ''
    if ($vid -and $script:VendorIds.ContainsKey($vid)) { $name = [string]$script:VendorIds[$vid] }
    if (-not $name) {
        foreach ($id in $all) {
            if (Test-DMMatch $id '^ACPI\\(INT|GenuineIntel)') { $name = 'Intel'; break }
            if (Test-DMMatch $id '^ACPI\\(AMDI|AuthenticAMD)') { $name = 'AMD'; break }
            if (Test-DMMatch $id '^ACPI\\(QCOM|VEN_QCOM)') { $name = 'Qualcomm'; break }
        }
    }
    if (-not $name -and $Manufacturer -and -not $Manufacturer.Trim().StartsWith('(', [System.StringComparison]::Ordinal)) { $name = $Manufacturer.Trim() }
    return [pscustomobject]@{ VendorId = $vid; Vendor = $name }
}

function Get-DMPciClassCode {
    param([string[]]$Ids)
    foreach ($id in @($Ids)) {
        $m = [regex]::Match([string]$id, 'CC_([0-9A-Fa-f]{4})')
        if ($m.Success) { return $m.Groups[1].Value.ToUpperInvariant() }
    }
    return ''
}

function Get-DMCategoryFromClassCode {
    # PCI sınıf kodu (CC_xxxx) -> kategori. Sürücüsü olmayan cihazlarda gerçek türü gösterir.
    param([string]$ClassCode, [string]$VendorId)
    switch -CaseSensitive ($ClassCode) {
        '0100' { return 'Storage' }
        '0101' { return 'SATA' }
        '0104' { return 'Storage' }
        '0106' { return 'SATA' }
        '0107' { return 'Storage' }
        '0108' { return 'NVMe' }
        '0180' { return 'Storage' }
        '0200' { return 'Network' }
        '0280' { return 'Wi-Fi' }
        '0300' { return 'GPU' }
        '0302' { return 'GPU' }
        '0380' { return 'GPU' }
        '0401' { return 'Audio' }
        '0403' { return 'Audio' }
        '0500' { return 'Chipset' }
        '0580' { return 'Chipset' }
        '0600' { return 'Chipset' }
        '0601' { return 'Chipset' }
        '0604' { return 'PCIe' }
        '0780' { if ($VendorId -ceq '8086') { return 'Intel MEI' } else { return 'System' } }
        '0805' { return 'Card Reader' }
        '0880' { return 'System' }
        '0C03' { return 'USB' }
        '0C05' { return 'SMBus' }
        '0C80' { return 'Serial IO' }
        '0D11' { return 'Bluetooth' }
        '1180' { return 'Chipset' }
    }
    return ''
}

function Get-DMCategoryFromName {
    param([string]$Name)
    if (Test-DMMatch $Name 'Bluetooth') { return 'Bluetooth' }
    if (Test-DMMatch $Name 'SM ?Bus') { return 'SMBus' }
    if (Test-DMMatch $Name 'Management Engine|\bMEI\b|HECI|Simple Communications Controller') { return 'Intel MEI' }
    if (Test-DMMatch $Name 'Serial IO|\bI2C\b|\bGPIO\b|\bUART\b|\bSPI\b') { return 'Serial IO' }
    if (Test-DMMatch $Name 'Card ?Reader|SD Host|SDHC|SDXC|\bMMC\b|Memory Stick') { return 'Card Reader' }
    if (Test-DMMatch $Name 'NVM ?Express|NVMe') { return 'NVMe' }
    if (Test-DMMatch $Name 'SATA|AHCI|\bATA\b|IDE Controller|RAID') { return 'SATA' }
    if (Test-DMMatch $Name 'xHCI|eXtensible Host|\bUSB\b') { return 'USB' }
    if (Test-DMMatch $Name '802\.11|Wireless|WLAN|Wi-?Fi') { return 'Wi-Fi' }
    if (Test-DMMatch $Name 'Ethernet|Network|\bLAN\b|GbE|Gigabit') { return 'Network' }
    if (Test-DMMatch $Name 'Audio|Sound|High Definition') { return 'Audio' }
    if (Test-DMMatch $Name 'Camera|Webcam') { return 'Camera' }
    if (Test-DMMatch $Name 'Root Port|PCI Express|PCIe') { return 'PCIe' }
    if (Test-DMMatch $Name 'Host Bridge|Host-PCI|\bLPC\b|ISA Bridge|Chipset|DRAM|Thermal Subsystem|Thermal Controller|Power Management Controller|\bPMC\b|\bPCH\b|Platform Controller|Memory Controller|\bPSP\b') { return 'Chipset' }
    if (Test-DMMatch $Name 'PCI-to-PCI|PCI standard|PCI Bus|PCI bridge|PCI Device|\bPCI\b') { return 'PCI' }
    return ''
}

function Get-DMDeviceCategory {
    param([string]$Class, [string]$Name, [string[]]$HardwareIds, [string[]]$CompatibleIds, [string]$VendorId, [int]$ProblemCode)
    $allIds = @($HardwareIds) + @($CompatibleIds)
    $cc = Get-DMPciClassCode -Ids $allIds
    $ccCat = ''
    if ($cc) { $ccCat = Get-DMCategoryFromClassCode -ClassCode $cc -VendorId $VendorId }
    $nameCat = Get-DMCategoryFromName -Name $Name
    $cls = ConvertTo-DMUpper $Class

    # Unknown: sınıfı boş (Diğer aygıtlar) veya Code 28 (sürücü yok). Gerçek tür ipucu olarak saklanır.
    if ($cls.Length -eq 0 -or $cls -ceq 'UNKNOWN' -or $ProblemCode -eq 28) {
        $hint = $ccCat
        if (-not $hint) { $hint = $nameCat }
        return [pscustomobject]@{ Category = 'Unknown'; Hint = $hint; ClassCode = $cc }
    }

    $cat = ''
    switch -CaseSensitive ($cls) {
        'DISPLAY' { $cat = 'GPU' }
        'PROCESSOR' { $cat = 'CPU' }
        'NET' {
            if (Test-DMMatch $Name 'Bluetooth') { $cat = 'Bluetooth' }
            elseif ((Test-DMMatch $Name '802\.11|Wireless|WLAN|Wi-?Fi') -or $ccCat -ceq 'Wi-Fi') { $cat = 'Wi-Fi' }
            else { $cat = 'Network' }
        }
        'BLUETOOTH' { $cat = 'Bluetooth' }
        'MEDIA' { $cat = 'Audio' }
        'AUDIOENDPOINT' { $cat = 'Audio' }
        'AUDIOPROCESSINGOBJECT' { $cat = 'Audio' }
        'SCSIADAPTER' {
            if ($ccCat -ceq 'NVMe' -or (Test-DMMatch $Name 'NVM ?Express|NVMe')) { $cat = 'NVMe' }
            elseif ($ccCat -ceq 'SATA' -or (Test-DMMatch $Name 'SATA|AHCI|RAID|\bRST\b')) { $cat = 'SATA' }
            else { $cat = 'Storage' }
        }
        'HDC' { $cat = 'SATA' }
        'DISKDRIVE' { $cat = 'Storage' }
        'CDROM' { $cat = 'Storage' }
        'VOLUME' { $cat = 'Storage' }
        'VOLUMESNAPSHOT' { $cat = 'Storage' }
        'FLOPPYDISK' { $cat = 'Storage' }
        'SDHOST' { $cat = 'Card Reader' }
        'MTD' { $cat = 'Card Reader' }
        'USB' { if (Test-DMMatch $Name 'Card ?Reader') { $cat = 'Card Reader' } else { $cat = 'USB' } }
        'USBDEVICE' { if (Test-DMMatch $Name 'Card ?Reader') { $cat = 'Card Reader' } else { $cat = 'USB' } }
        'HIDCLASS' { $cat = 'HID' }
        'KEYBOARD' { $cat = 'HID' }
        'MOUSE' { $cat = 'HID' }
        'MONITOR' { $cat = 'Monitor' }
        'CAMERA' { $cat = 'Camera' }
        'IMAGE' { $cat = 'Camera' }
        'PRINTER' { $cat = 'Printer' }
        'PRINTQUEUE' { $cat = 'Printer' }
        'SYSTEM' {
            if ($nameCat) { $cat = $nameCat } elseif ($ccCat) { $cat = $ccCat } else { $cat = 'System' }
        }
    }
    if (-not $cat) {
        if ($ccCat) { $cat = $ccCat } else { $cat = 'System' }
    }
    return [pscustomobject]@{ Category = $cat; Hint = ''; ClassCode = $cc }
}

function Get-DMProblemInfo {
    # Code 28, 10, 31, 43, 22, 1, 18, 24 ve diğer ConfigManagerErrorCode değerleri
    param([int]$Code, [string]$Category, [string]$Status)
    $text = 'Çalışıyor'
    $severity = 'None'
    $kind = 'OK'
    $isProblem = $false
    $missing = $false
    $disabled = $false
    switch ($Code) {
        0 { }
        1 { $text = 'Yanlış yapılandırılmış (Code 1)'; $severity = 'Error'; $kind = 'Failed'; $isProblem = $true }
        10 { $text = 'Cihaz başlatılamıyor (Code 10)'; $severity = 'Error'; $kind = 'Failed'; $isProblem = $true }
        18 { $text = 'Sürücüler yeniden yüklenmeli (Code 18)'; $severity = 'Error'; $kind = 'Missing'; $isProblem = $true; $missing = $true }
        22 { $text = 'Devre dışı (Code 22)'; $severity = 'Warning'; $kind = 'Disabled'; $isProblem = $true; $disabled = $true }
        24 { $text = 'Cihaz bağlı değil veya sürücüleri eksik (Code 24)'; $severity = 'Warning'; $kind = 'Problem'; $isProblem = $true }
        28 { $text = 'Sürücü yüklü değil (Code 28)'; $severity = 'Error'; $kind = 'Missing'; $isProblem = $true; $missing = $true }
        31 { $text = 'Windows sürücüyü yükleyemedi (Code 31)'; $severity = 'Error'; $kind = 'Failed'; $isProblem = $true }
        43 { $text = 'Cihaz sorun bildirdi ve durduruldu (Code 43)'; $severity = 'Error'; $kind = 'Failed'; $isProblem = $true }
        default { $text = ('Sorunlu (Code {0})' -f $Code); $severity = 'Error'; $kind = 'Problem'; $isProblem = $true }
    }
    if ($Code -eq 0 -and (Test-DMEqual $Status 'Error')) {
        $text = 'Hata durumu bildiriliyor'; $severity = 'Error'; $kind = 'Problem'; $isProblem = $true
    }
    if ($missing -and (@('Unknown', 'Chipset', 'Storage', 'SATA', 'NVMe', 'Network', 'Wi-Fi') -contains $Category)) { $severity = 'Critical' }
    return [pscustomobject]@{ Text = $text; Severity = $severity; Kind = $kind; IsProblem = $isProblem; IsMissing = $missing; IsDisabled = $disabled }
}

function Get-DMInventory {
    # 5-7. adımlar: PnP taraması, problem tespiti, mevcut sürücüler. Sonuç önbelleğe alınır.
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('Inventory')) { return $script:Cache['Inventory'] }
    $raw = @(Get-DMRawDevices -Refresh:$Refresh)
    $drv = Get-DMSignedDriverMap -Refresh:$Refresh
    $items = New-Object System.Collections.ArrayList
    foreach ($d in $raw) {
        try {
            $instanceId = [string](Get-DMProp $d 'InstanceId', 'PNPDeviceID', 'DeviceID')
            if ([string]::IsNullOrEmpty($instanceId)) { continue }
            $name = [string](Get-DMProp $d 'FriendlyName', 'Name')
            if ([string]::IsNullOrEmpty($name)) { $name = $instanceId }
            $class = [string](Get-DMProp $d 'Class', 'PNPClass')
            $code = ConvertTo-DMInt (Get-DMProp $d 'ConfigManagerErrorCode')
            if ($code -eq 0) {
                $pc = ConvertTo-DMInt (Get-DMProp $d 'Problem')
                if ($pc -gt 0) { $code = $pc }
            }
            $status = [string](Get-DMProp $d 'Status')
            $manufacturer = [string](Get-DMProp $d 'Manufacturer')
            $service = [string](Get-DMProp $d 'Service')
            $ids = Get-DMDeviceIdLists -RawDevice $d -InstanceId $instanceId
            $vendor = Get-DMVendorInfo -Ids $ids.HardwareIds -Manufacturer $manufacturer -InstanceId $instanceId
            $catInfo = Get-DMDeviceCategory -Class $class -Name $name -HardwareIds $ids.HardwareIds -CompatibleIds $ids.CompatibleIds -VendorId $vendor.VendorId -ProblemCode $code
            $prob = Get-DMProblemInfo -Code $code -Category $catInfo.Category -Status $status
            $key = ConvertTo-DMUpper $instanceId
            $sd = $null
            if ($drv.ContainsKey($key)) { $sd = $drv[$key] }
            $isVirtual = Test-DMMatch $instanceId '^(ROOT|SWD|HTREE)\\'
            # Sınıfsız fakat çalışan sanal kök düğümler (ör. HTREE\ROOT\0) bilinmeyen cihaz sayılmaz
            if ($catInfo.Category -ceq 'Unknown' -and $code -eq 0 -and $isVirtual) { $catInfo = [pscustomobject]@{ Category = 'System'; Hint = ''; ClassCode = $catInfo.ClassCode } }
            # Basic Display yalnızca fiziksel ekran bağdaştırıcısında anlamlıdır (ROOT\BASICDISPLAY sürücü düğümü hariç)
            $isBasic = (-not $isVirtual) -and ($catInfo.Category -ceq 'GPU') -and ((Test-DMEqual $service 'BasicDisplay') -or (Test-DMMatch $name 'Microsoft Basic Display') -or ($null -ne $sd -and (Test-DMEqual $sd.InfName 'display.inf')))
            $missing = $prob.IsMissing -or $isBasic -or ($catInfo.Category -ceq 'Unknown')
            $kind = $prob.Kind
            if ($isBasic -and $kind -ceq 'OK') { $kind = 'Missing' }
            $priorityCat = $catInfo.Category
            if ($priorityCat -ceq 'Unknown' -and $catInfo.Hint) { $priorityCat = $catInfo.Hint }
            $priority = 5
            if ($script:CategoryPriority.ContainsKey($priorityCat)) { $priority = [int]$script:CategoryPriority[$priorityCat] }
            if ($catInfo.Category -ceq 'Unknown' -and $priority -gt 2) { $priority = 2 }
            $driverVersion = ''; $driverProvider = ''; $driverDate = ''; $infName = ''; $signed = $null; $signer = ''
            if ($null -ne $sd) {
                $driverVersion = $sd.DriverVersion; $driverProvider = $sd.Provider; $driverDate = $sd.DriverDate
                $infName = $sd.InfName; $signed = $sd.IsSigned; $signer = $sd.Signer
            }
            [void]$items.Add([pscustomobject]@{
                    Name            = $name
                    InstanceId      = $instanceId
                    Class           = $class
                    Category        = $catInfo.Category
                    HintCategory    = $catInfo.Hint
                    ClassCode       = $catInfo.ClassCode
                    Vendor          = $vendor.Vendor
                    VendorId        = $vendor.VendorId
                    Manufacturer    = $manufacturer
                    Status          = $status
                    ProblemCode     = $code
                    ProblemText     = $prob.Text
                    Kind            = $kind
                    Severity        = $prob.Severity
                    IsProblem       = $prob.IsProblem
                    IsMissingDriver = [bool]$missing
                    IsDisabled      = $prob.IsDisabled
                    IsVirtual       = $isVirtual
                    IsBasicDisplay  = [bool]$isBasic
                    Service         = $service
                    DriverVersion   = $driverVersion
                    DriverProvider  = $driverProvider
                    DriverDate      = $driverDate
                    InfName         = $infName
                    DriverSigned    = $signed
                    Signer          = $signer
                    HardwareIds     = [string[]]$ids.HardwareIds
                    CompatibleIds   = [string[]]$ids.CompatibleIds
                    Priority        = $priority
                })
        } catch {
            Write-DMLog -Level Warning -Action 'PnpScan' -DeviceName ([string](Get-DMProp $d 'InstanceId', 'PNPDeviceID')) -Result 'Cihaz işlenemedi' -ErrorText $_.Exception.Message
        }
    }
    $sorted = @($items | Sort-Object -Property Priority, Category, Name)
    Write-DMLog -Level Info -Action 'PnpScan' -Source ([string]$script:Cache['RawDevicesSource']) -Result ('{0} cihaz tarandı' -f $sorted.Count) -Quiet
    $script:Cache['Inventory'] = $sorted
    return $sorted
}

function Get-DMTargetInventory {
    # -Device ve -Category filtrelerini uygular.
    $all = @(Get-DMInventory)
    $df = [string]$script:Opt.DeviceFilter
    $cf = @($script:Opt.CategoryFilter)
    if ([string]::IsNullOrEmpty($df) -and $cf.Count -eq 0) { return $all }
    $out = New-Object System.Collections.ArrayList
    foreach ($d in $all) {
        if ($df -and -not ((Test-DMContains $d.Name $df) -or (Test-DMContains $d.InstanceId $df))) { continue }
        if ($cf.Count -gt 0) {
            $k1 = ConvertTo-DMCategoryKey $d.Category
            $k2 = ConvertTo-DMCategoryKey $d.HintCategory
            if (-not (($cf -ccontains $k1) -or ($k2 -and ($cf -ccontains $k2)))) { continue }
        }
        [void]$out.Add($d)
    }
    return $out.ToArray()
}

function Get-DMDeviceByInstanceId {
    param([string]$InstanceId)
    foreach ($d in @(Get-DMInventory)) { if (Test-DMEqual $d.InstanceId $InstanceId) { return $d } }
    return $null
}

function Get-DMIdIndex {
    # HardwareId/CompatibleId -> cihaz eşlemesi (Rank: 0.. donanım kimliği, 100.. uyumlu kimlik)
    param([object[]]$Inventory)
    $map = New-DMMap
    foreach ($dev in $Inventory) {
        $rank = 0
        foreach ($id in @($dev.HardwareIds)) {
            if (-not $map.ContainsKey($id)) { $map[$id] = New-Object System.Collections.ArrayList }
            [void]$map[$id].Add([pscustomobject]@{ Device = $dev; Rank = $rank })
            $rank++
        }
        $rank = 100
        foreach ($id in @($dev.CompatibleIds)) {
            if (-not $map.ContainsKey($id)) { $map[$id] = New-Object System.Collections.ArrayList }
            [void]$map[$id].Add([pscustomobject]@{ Device = $dev; Rank = $rank })
            $rank++
        }
    }
    return $map
}

function Get-DMCatalogUrl {
    param([string[]]$HardwareIds)
    $first = ''
    foreach ($id in @($HardwareIds)) { if ($id) { $first = $id; break } }
    if (-not $first) { return '' }
    $m = [regex]::Match($first, '^(PCI\\VEN_[0-9A-F]{4}&DEV_[0-9A-F]{4})')
    if ($m.Success) { $first = $m.Groups[1].Value }
    return ('https://www.catalog.update.microsoft.com/Search.aspx?q=' + [Uri]::EscapeDataString($first))
}

function Get-DMManualRecommendation {
    # Otomatik kaynak yoksa yalnızca resmi sayfaları önerir; hiçbir şey indirilmez.
    param($Dev)
    $cat = $Dev.Category
    if ($cat -ceq 'Unknown' -and $Dev.HintCategory) { $cat = $Dev.HintCategory }
    $board = Get-DMBoardSupport
    $parts = New-Object System.Collections.Generic.List[string]
    if ($cat -ceq 'GPU' -and $script:GpuVendorUrls.ContainsKey([string]$Dev.Vendor)) {
        $parts.Add(([string]$Dev.Vendor) + ' resmi sayfası: ' + $script:GpuVendorUrls[[string]$Dev.Vendor])
    } elseif ((Test-DMEqual $Dev.Vendor 'Intel') -and (@('Chipset', 'SMBus', 'Intel MEI', 'Serial IO', 'SATA', 'PCIe', 'PCI', 'USB') -contains $cat)) {
        if ($board.Url) { $parts.Add('Anakart destek sayfası (chipset/MEI/Serial IO): ' + $board.Url) }
        $parts.Add('Intel resmi sayfası: ' + $script:GpuVendorUrls['Intel'])
    } elseif ($board.Url) {
        $parts.Add($board.Vendor + ' resmi destek sayfası: ' + $board.Url)
    } else {
        $parts.Add('Cihaz/anakart üreticisinin resmi destek sayfası')
    }
    $cu = Get-DMCatalogUrl -HardwareIds $Dev.HardwareIds
    if ($cu) { $parts.Add('Microsoft Update Catalog: ' + $cu) }
    return ($parts -join ' | ')
}

#endregion

#region GPU ve Intel platform değerlendirmesi

function ConvertTo-DMNvidiaVersion {
    # Windows sürücü sürümünü NVIDIA sürümüne çevirir: 31.0.15.5222 -> 552.22
    param([string]$DriverVersion)
    if ([string]::IsNullOrEmpty($DriverVersion)) { return '' }
    $parts = $DriverVersion.Split('.')
    if ($parts.Count -lt 4) { return '' }
    $digits = [regex]::Replace(($parts[2] + $parts[3]), '\D', '')
    if ($digits.Length -lt 5) { return '' }
    $last5 = $digits.Substring($digits.Length - 5)
    return ($last5.Substring(0, 3) + '.' + $last5.Substring(3))
}

function Get-DMGpuReport {
    if ($script:Cache.ContainsKey('GpuReport')) { return $script:Cache['GpuReport'] }
    $rows = New-Object System.Collections.ArrayList
    foreach ($d in @(Get-DMInventory)) {
        $isGpu = ($d.Category -ceq 'GPU') -or ($d.Category -ceq 'Unknown' -and $d.HintCategory -ceq 'GPU')
        if (-not $isGpu -or $d.IsVirtual) { continue }
        $vendor = [string]$d.Vendor
        $url = ''
        if ($script:GpuVendorUrls.ContainsKey($vendor)) { $url = $script:GpuVendorUrls[$vendor] }
        $providerMatchesVendor = $false
        if ($vendor -ceq 'NVIDIA') { $providerMatchesVendor = Test-DMMatch $d.DriverProvider 'NVIDIA' }
        elseif ($vendor -ceq 'AMD') { $providerMatchesVendor = Test-DMMatch $d.DriverProvider 'AMD|Advanced Micro|\bATI\b' }
        elseif ($vendor -ceq 'Intel') { $providerMatchesVendor = Test-DMMatch $d.DriverProvider 'Intel' }
        elseif ($vendor -ceq 'Qualcomm') { $providerMatchesVendor = Test-DMMatch $d.DriverProvider 'Qualcomm' }
        $state = 'Kurulu'
        if ($d.IsProblem) { $state = 'Sorunlu: ' + $d.ProblemText }
        elseif ($d.IsBasicDisplay) { $state = 'Microsoft Basic Display Adapter kullanılıyor (üretici sürücüsü yok)' }
        elseif ($providerMatchesVendor) { $state = 'Üretici sürücüsü kurulu ve çalışıyor' }
        elseif (Test-DMMatch $d.DriverProvider 'Microsoft') { $state = 'Microsoft sağlayıcılı sürücü' }
        $notes = New-Object System.Collections.Generic.List[string]
        $nv = ''
        if ($vendor -ceq 'NVIDIA') {
            if ($providerMatchesVendor) { $nv = ConvertTo-DMNvidiaVersion $d.DriverVersion }
            if (Test-DMMatch $d.Name 'GTX\s*10[5-8]0|GT\s*1030|TITAN\s*Xp|Quadro\s*P\d{3,4}') {
                $notes.Add("Pascal (GTX 10 serisi): Güncel desteklenen NVIDIA branch'leri bu GPU'yu destekliyor; gelecekteki branch'ler desteği bırakabilir. NVIDIA sayfasında modelinizi seçerek sunulan sürücüyü kullanın; zorla kurulum yapılmaz.")
            }
        }
        if (-not $d.IsProblem -and -not $d.IsBasicDisplay -and $providerMatchesVendor) {
            $notes.Add('Çalışan sürücü yeniden kurulmayacak (idempotent).')
        }
        if ($d.IsBasicDisplay -or $d.IsProblem) {
            $notes.Add('Önce Windows Update denenir; yoksa resmi üretici sayfası kullanılmalıdır (EXE otomatik indirilmez).')
        }
        [void]$rows.Add([pscustomobject]@{
                Name           = $d.Name
                Vendor         = $vendor
                InstanceId     = $d.InstanceId
                State          = $state
                DriverProvider = $d.DriverProvider
                DriverVersion  = $d.DriverVersion
                VendorVersion  = $nv
                DriverDate     = $d.DriverDate
                IsBasicDisplay = $d.IsBasicDisplay
                ProblemCode    = $d.ProblemCode
                OfficialUrl    = $url
                Notes          = $notes.ToArray()
            })
    }
    $arr = $rows.ToArray()
    $script:Cache['GpuReport'] = $arr
    return $arr
}

function Get-DMIntelPlatformReport {
    # Intel platform bileşenleri ayrı ayrı değerlendirilir (CPU modelinden chipset çıkarımı yapılmaz).
    if ($script:Cache.ContainsKey('IntelReport')) { return $script:Cache['IntelReport'] }
    $intel = @(Get-DMInventory | Where-Object { ($_.VendorId -ceq '8086' -or $_.VendorId -ceq '8087' -or (Test-DMEqual $_.Vendor 'Intel')) -and -not $_.IsVirtual })
    $rows = New-Object System.Collections.ArrayList
    if ($intel.Count -gt 0) {
        $areas = @(
            @('Chipset', 'Chipset'), @('SMBus', 'SMBus'), @('Intel MEI', 'Management Engine (MEI)'), @('Serial IO', 'Serial IO'),
            @('SATA', 'SATA/AHCI/RST'), @('NVMe', 'NVMe'), @('USB', 'USB'), @('Network', 'Ethernet'), @('Wi-Fi', 'Wi-Fi'),
            @('Bluetooth', 'Bluetooth'), @('GPU', 'Graphics'), @('Audio', 'Audio'), @('PCIe', 'PCIe Root Port'))
        foreach ($area in $areas) {
            $devs = @($intel | Where-Object { $_.Category -ceq $area[0] -or $_.HintCategory -ceq $area[0] })
            if ($devs.Count -eq 0) {
                [void]$rows.Add([pscustomobject]@{ Area = $area[1]; Devices = 0; Problems = 0; Providers = ''; Versions = ''; Assessment = 'Algılanmadı' })
                continue
            }
            $probs = @($devs | Where-Object { $_.IsProblem -or $_.IsMissingDriver })
            $providers = @($devs | ForEach-Object { $_.DriverProvider } | Where-Object { $_ } | Sort-Object -Unique)
            $versions = @($devs | ForEach-Object { $_.DriverVersion } | Where-Object { $_ } | Sort-Object -Unique)
            $assessment = ''
            if ($probs.Count -gt 0) {
                $assessment = 'Sorunlu/eksik: ' + (($probs | ForEach-Object { $_.ProblemText } | Sort-Object -Unique) -join '; ')
            } elseif (@($providers | Where-Object { Test-DMMatch $_ 'Intel' }).Count -gt 0) {
                $assessment = 'Intel sürücüsü kurulu ve çalışıyor'
            } else {
                $assessment = 'Windows yerleşik sürücüsü çalışıyor (genellikle yeterli; Intel/anakart paketi opsiyonel)'
            }
            [void]$rows.Add([pscustomobject]@{ Area = $area[1]; Devices = $devs.Count; Problems = $probs.Count; Providers = ($providers -join ', '); Versions = ($versions -join ', '); Assessment = $assessment })
        }
    }
    $arr = $rows.ToArray()
    $script:Cache['IntelReport'] = $arr
    return $arr
}

#endregion

#region Windows Update (COM API: Microsoft.Update.Session)

function Get-DMDefaultDriversPath {
    # KaanUtil düzeni: <kök>\tools\DriverManager.ps1 ve <kök>\Drivers. Başka bir yere kopyalanmış
    # script kendi klasöründeki .\Drivers'ı kullanır.
    if ((Split-Path -Leaf $script:BaseDir) -ieq 'tools') {
        $root = Split-Path -Parent $script:BaseDir
        if (-not [string]::IsNullOrEmpty($root) -and (Test-Path -LiteralPath (Join-Path $root 'Compile.ps1') -PathType Leaf)) {
            return (Join-Path $root 'Drivers')
        }
    }
    return (Join-Path $script:BaseDir 'Drivers')
}

function Close-DMWUSession {
    if ($null -ne $script:WUComMap) {
        foreach ($key in @($script:WUComMap.Keys)) {
            $comObj = $script:WUComMap[$key]
            if ($null -ne $comObj -and [System.Runtime.InteropServices.Marshal]::IsComObject($comObj)) {
                try { [void][System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($comObj) } catch { $null = $_ }
            }
        }
        $script:WUComMap.Clear()
    }
    if ($null -ne $script:WUSession) {
        if ([System.Runtime.InteropServices.Marshal]::IsComObject($script:WUSession)) {
            try { [void][System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($script:WUSession) } catch { $null = $_ }
        }
        $script:WUSession = $null
    }
    if ($null -ne $script:WUSearchPs) {
        try { $script:WUSearchPs.Dispose() } catch { $null = $_ }
        $script:WUSearchPs = $null
    }
}

function Invoke-DMWUSearchWithTimeout {
    # IUpdateSearcher.Search senkrondur ve takılırsa geri dönmez; BeginSearch PowerShell'den geri
    # çağırma nesnesi olmadan kullanılamaz. Arama bu yüzden ayrı bir runspace'te yapılır ve en fazla
    # TimeoutSec beklenir. COM RCW'ler kullanılırken kaynak runspace canlı tutulur ve Close-DMWUSession
    # ile serbest bırakılır.
    param([Parameter(Mandatory = $true)][string]$Criteria, [int]$TimeoutSec = 300, [string]$ClientName = 'KaanUtil DriverManager')
    Close-DMWUSession
    $ps = [powershell]::Create()
    $disposeHere = $true
    try {
        $null = $ps.AddScript({
                param($criteria, $clientName)
                $session = New-Object -ComObject 'Microsoft.Update.Session' -ErrorAction Stop
                try { $session.ClientApplicationID = $clientName } catch { $null = $_ }
                $searcher = $session.CreateUpdateSearcher()
                try { $searcher.Online = $true } catch { $null = $_ }
                [pscustomobject]@{ Session = $session; Result = $searcher.Search($criteria) }
            }).AddArgument($Criteria).AddArgument($ClientName)
        $handle = $ps.BeginInvoke()
        if (-not $handle.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds($TimeoutSec))) {
            # Takılı COM çağrısı durdurulamayabilir; arka planda asenkron temizlik kaydet
            $timedOutPs = $ps
            $timedOutHandle = $handle
            $null = $timedOutPs.BeginStop($null, $null)
            try {
                [void][System.Threading.ThreadPool]::RegisterWaitForSingleObject(
                    $timedOutHandle.AsyncWaitHandle,
                    [System.Threading.WaitOrTimerCallback]{
                        param($state, $timedOut)
                        try { $state.Ps.EndInvoke($state.Handle) } catch { $null = $_ }
                        try { $state.Ps.Dispose() } catch { $null = $_ }
                    },
                    [pscustomobject]@{ Ps = $timedOutPs; Handle = $timedOutHandle },
                    30000,
                    $true
                )
            } catch {
                try { $timedOutPs.Dispose() } catch { $null = $_ }
            }
            $disposeHere = $false
            throw (New-Object System.OperationCanceledException ('Windows Update araması {0} sn içinde bitmedi (zaman aşımı).' -f $TimeoutSec))
        }
        $output = @($ps.EndInvoke($handle))
        if ($output.Count -eq 0 -or $null -eq $output[0].Result) {
            if ($ps.Streams.Error.Count -gt 0) { throw $ps.Streams.Error[0].Exception }
            throw (New-Object System.InvalidOperationException 'Windows Update araması sonuç döndürmedi.')
        }
        $script:WUSearchPs = $ps
        $disposeHere = $false
        return $output[0]
    } finally {
        if ($disposeHere -and $null -ne $ps) {
            try { $ps.Dispose() } catch { $null = $_ }
        }
    }
}

function Search-DMWindowsUpdateDrivers {
    # 8-9. adımlar: IUpdateSearcher "IsInstalled=0 and Type='Driver'" (salt okunur arama).
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('WUSearch')) { return $script:Cache['WUSearch'] }
    $res = [pscustomobject]@{ Performed = $false; Success = $false; Reason = ''; Count = 0; Updates = @() }
    $script:Cache['WUSearch'] = $res
    if ($script:Opt.Offline) {
        $res.Reason = 'Offline mod: Windows Update atlandı (yerel depo / DriverStore kullanılır).'
        Write-DMLog -Level Info -Action 'WUSearch' -Result $res.Reason -Quiet
        return $res
    }
    $net = Test-DMInternet
    if (-not $net.Online) {
        $res.Reason = 'İnternet yok: Windows Update atlandı. Alternatifler: -DriversPath (yerel/USB sürücü klasörü), Windows DriverStore.'
        Write-DMLog -Level Warning -Action 'WUSearch' -Result $res.Reason
        return $res
    }
    $svc = Get-DMWindowsUpdateServiceState
    if (Test-DMEqual $svc.StartMode 'Disabled') {
        $res.Reason = 'Windows Update hizmeti (wuauserv) devre dışı. Ayar değiştirilmedi; hizmeti kendiniz etkinleştirebilirsiniz.'
        Write-DMLog -Level Warning -Action 'WUSearch' -Result $res.Reason
        return $res
    }
    Write-DMOut '  Windows Update sürücü taraması yapılıyor (birkaç dakika sürebilir)...' 'Info'
    $res.Performed = $true
    try {
        $criteria = "IsInstalled=0 and Type='Driver'"
        $timeoutSec = [int]$script:Opt.UpdateTimeoutSec
        if ($timeoutSec -le 0) { $timeoutSec = 300 }
        $search = Invoke-DMWithRetry -Action 'WUSearch' -ScriptBlock { Invoke-DMWUSearchWithTimeout -Criteria $criteria -TimeoutSec $timeoutSec -ClientName $script:ToolName }
        $searchResult = $search.Result
        $script:WUSession = $search.Session
        $inv = @(Get-DMInventory)
        $idx = Get-DMIdIndex -Inventory $inv
        $list = New-Object System.Collections.ArrayList
        $count = 0
        try { $count = [int]$searchResult.Updates.Count } catch { $count = 0 }
        for ($i = 0; $i -lt $count; $i++) {
            try {
                $u = $searchResult.Updates.Item($i)
                if ($u.IsHidden) { continue }
                $updateId = [string]$u.Identity.UpdateID
                $hwid = ConvertTo-DMUpper ([string]$u.DriverHardwareID)
                $best = New-DMMap
                if ($hwid -and $idx.ContainsKey($hwid)) {
                    foreach ($entry in @($idx[$hwid])) {
                        $k = $entry.Device.InstanceId
                        if (-not $best.ContainsKey($k) -or $best[$k].Rank -gt $entry.Rank) { $best[$k] = $entry }
                    }
                }
                $wuDate = Format-DMDate $u.DriverVerDate
                $matchedIds = New-Object System.Collections.Generic.List[string]
                $matchedNames = New-Object System.Collections.Generic.List[string]
                $relevance = 'NoDevice'
                $bestRank = 999
                foreach ($entry in $best.Values) {
                    $dv = $entry.Device
                    $matchedIds.Add($dv.InstanceId)
                    $matchedNames.Add($dv.Name)
                    if ($entry.Rank -lt $bestRank) { $bestRank = $entry.Rank }
                    $r = 'NotNewer'
                    if ($dv.IsMissingDriver) { $r = 'Missing' }
                    elseif ($dv.IsProblem -and -not $dv.IsDisabled) { $r = 'Problem' }
                    elseif ([string]::IsNullOrEmpty($dv.DriverDate) -or [string]::CompareOrdinal($wuDate, $dv.DriverDate) -gt 0) { $r = 'Update' }
                    if ($relevance -ceq 'NoDevice' -or $r -ceq 'Missing' -or ($r -ceq 'Problem' -and $relevance -cne 'Missing') -or ($r -ceq 'Update' -and $relevance -ceq 'NotNewer')) { $relevance = $r }
                }
                $titleVersion = ''
                $tv = [regex]::Match([string]$u.Title, '\d+(\.\d+){2,3}')
                if ($tv.Success) { $titleVersion = $tv.Value }
                $sizeMb = 0
                try { $sizeMb = [math]::Round(([double]$u.MaxDownloadSize) / 1MB, 1) } catch { $sizeMb = 0 }
                $rebootBehavior = 0
                try { $rebootBehavior = ConvertTo-DMInt $u.InstallationBehavior.RebootBehavior } catch { $rebootBehavior = 0 }
                $matchType = ''
                if ($best.Count -gt 0) { if ($bestRank -ge 100) { $matchType = 'CompatibleId' } else { $matchType = 'HardwareId' } }
                $script:WUComMap[$updateId] = $u
                [void]$list.Add([pscustomobject]@{
                        UpdateId           = $updateId
                        Title              = [string]$u.Title
                        HardwareId         = $hwid
                        DriverClass        = [string]$u.DriverClass
                        Manufacturer       = [string]$u.DriverManufacturer
                        Model              = [string]$u.DriverModel
                        Provider           = [string]$u.DriverProvider
                        DriverDate         = $wuDate
                        TitleVersion       = $titleVersion
                        SizeMB             = $sizeMb
                        RebootBehavior     = $rebootBehavior
                        MatchType          = $matchType
                        Relevance          = $relevance
                        MatchedInstanceIds = $matchedIds.ToArray()
                        MatchedDevices     = $matchedNames.ToArray()
                    })
            } catch {
                Write-DMLog -Level Warning -Action 'WUSearch' -Result ('Güncelleme #{0} okunamadı' -f $i) -ErrorText $_.Exception.Message
            }
        }
        $res.Updates = $list.ToArray()
        $res.Count = $list.Count
        $res.Success = $true
        $res.Reason = ('{0} uygulanabilir sürücü güncellemesi bulundu' -f $list.Count)
        Write-DMLog -Level Info -Action 'WUSearch' -Source 'WindowsUpdate' -Result $res.Reason -Quiet
    } catch {
        $res.Success = $false
        $res.Reason = 'Windows Update araması başarısız: ' + (Get-DMHResultText $_.Exception) + ' ' + $_.Exception.Message
        Write-DMLog -Level Error -Action 'WUSearch' -Source 'WindowsUpdate' -Result 'Arama başarısız' -ErrorText $res.Reason
    }
    return $res
}

function New-DMOpResult {
    param([bool]$Success, [bool]$RebootRequired = $false, [bool]$NoChange = $false, [bool]$Blocked = $false, [string]$Code = '', [string]$Message = '')
    return [pscustomobject]@{ Success = $Success; RebootRequired = $RebootRequired; NoChange = $NoChange; Blocked = $Blocked; Code = $Code; Message = $Message }
}

function Install-DMWindowsUpdateItem {
    # IUpdateDownloader + IUpdateInstaller; yalnızca Install/Repair/Update/Unattended modlarında çağrılır.
    param($Item)
    $u = $null
    if ($script:WUComMap.ContainsKey($Item.UpdateId)) { $u = $script:WUComMap[$Item.UpdateId] }
    if ($null -eq $u -or $null -eq $script:WUSession) {
        return (New-DMOpResult -Success $false -Message 'Windows Update nesnesi bulunamadı (arama yeniden yapılmalı).')
    }
    try {
        if (-not $u.EulaAccepted) { $u.AcceptEula() }
    } catch {
        Write-DMLog -Level Warning -Action 'WUInstall' -DeviceName $Item.Device -Result 'EULA kabul edilemedi' -ErrorText $_.Exception.Message
    }
    $coll = New-Object -ComObject 'Microsoft.Update.UpdateColl'
    $downloader = $null
    $dl = $null
    $installer = $null
    $ir = $null
    $ur = $null
    try {
        [void]$coll.Add($u)
        if (-not $u.IsDownloaded) {
            $downloader = $script:WUSession.CreateUpdateDownloader()
            $downloader.Updates = $coll
            $dl = Invoke-DMWithRetry -Action 'WUDownload' -DeviceName $Item.Device -ScriptBlock { $downloader.Download() }
            $dlCode = ConvertTo-DMInt $dl.ResultCode
            if ($dlCode -ne 2 -and $dlCode -ne 3) {
                return (New-DMOpResult -Success $false -Code ([string]$dlCode) -Message ('İndirme başarısız (ResultCode {0})' -f $dlCode))
            }
        }
        $installer = $script:WUSession.CreateUpdateInstaller()
        try { $installer.AllowSourcePrompts = $false } catch { Write-Verbose 'AllowSourcePrompts ayarlanamadı.' }
        $installer.Updates = $coll
        $ir = Invoke-DMWithRetry -Action 'WUInstall' -DeviceName $Item.Device -ScriptBlock {
            if ($installer.IsBusy) { throw (New-Object System.TimeoutException 'Windows Update yükleyicisi meşgul.') }
            $installer.Install()
        }
        $ur = $ir.GetUpdateResult(0)
        $rc = ConvertTo-DMInt $ur.ResultCode
        $hr = ('0x{0:X8}' -f (ConvertTo-DMInt $ur.HResult))
        $reboot = ([bool]$ir.RebootRequired) -or ([bool]$ur.RebootRequired)
        if ($rc -eq 2 -or $rc -eq 3) {
            $msg = 'Windows Update kurulumu başarılı'
            if ($rc -eq 3) { $msg = 'Windows Update kurulumu uyarılarla tamamlandı' }
            return (New-DMOpResult -Success $true -RebootRequired $reboot -Code ([string]$rc) -Message $msg)
        }
        return (New-DMOpResult -Success $false -RebootRequired $reboot -Code ('{0}/{1}' -f $rc, $hr) -Message ('Windows Update kurulumu başarısız (ResultCode {0}, HResult {1})' -f $rc, $hr))
    } finally {
        foreach ($comObj in @($ur, $ir, $installer, $dl, $downloader, $coll)) {
            if ($null -ne $comObj -and [System.Runtime.InteropServices.Marshal]::IsComObject($comObj)) {
                try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($comObj) } catch { $null = $_ }
            }
        }
    }
}

#endregion

#region Offline sürücü deposu (INF ayrıştırma, eşleştirme, imza)

function Remove-DMInfComment {
    param([string]$Line)
    $semi = $Line.IndexOf(';')
    if ($semi -lt 0) { return $Line }
    if ($Line.IndexOf('"') -lt 0) { return $Line.Substring(0, $semi) }
    $inQuote = $false
    for ($i = 0; $i -lt $Line.Length; $i++) {
        $ch = $Line[$i]
        if ($ch -ceq [char]'"') { $inQuote = -not $inQuote }
        elseif ($ch -ceq [char]';' -and -not $inQuote) { return $Line.Substring(0, $i) }
    }
    return $Line
}

function Read-DMInfSections {
    param([string]$Path)
    $text = [System.IO.File]::ReadAllText($Path)
    $sections = New-DMMap
    $current = $null
    $pending = ''
    foreach ($rawLine in [regex]::Split($text, "\r\n|\n|\r")) {
        $line = (Remove-DMInfComment -Line $rawLine).Trim()
        if ($pending.Length -gt 0) { $line = $pending + $line; $pending = '' }
        if ($line.EndsWith('\', [System.StringComparison]::Ordinal)) { $pending = $line.Substring(0, $line.Length - 1); continue }
        if ($line.Length -eq 0) { continue }
        if ($line.StartsWith('[', [System.StringComparison]::Ordinal) -and $line.EndsWith(']', [System.StringComparison]::Ordinal)) {
            $current = $line.Substring(1, $line.Length - 2).Trim()
            if (-not $sections.ContainsKey($current)) { $sections[$current] = New-Object System.Collections.Generic.List[string] }
            continue
        }
        if ($null -ne $current) { $sections[$current].Add($line) }
    }
    return $sections
}

function Split-DMInfLine {
    param([string]$Line)
    $eq = $Line.IndexOf('=')
    if ($eq -lt 0) { return [pscustomobject]@{ Key = ''; Value = $Line.Trim() } }
    return [pscustomobject]@{ Key = $Line.Substring(0, $eq).Trim(); Value = $Line.Substring($eq + 1).Trim() }
}

function Resolve-DMInfString {
    param([string]$Text, $Strings)
    if ([string]::IsNullOrEmpty($Text)) { return '' }
    $result = $Text
    foreach ($m in [regex]::Matches($Text, '%([^%]+)%')) {
        $k = $m.Groups[1].Value
        if ($Strings.ContainsKey($k)) { $result = $result.Replace($m.Value, [string]$Strings[$k]) }
    }
    return $result.Trim().Trim('"')
}

function Test-DMInfDecoration {
    # NT<arch>[.major[.minor[.productType[.suiteMask[.build]]]]] süslemesinin bu sisteme uygunluğu
    param([string]$Decoration, [string]$Arch, [int]$Build)
    $parts = $Decoration.Trim().Split('.')
    $first = $parts[0].Trim().ToUpperInvariant()
    if (-not $first.StartsWith('NT', [System.StringComparison]::Ordinal)) { return $false }
    $archPart = $first.Substring(2)
    if ($archPart.Length -gt 0 -and $archPart -cne $Arch) { return $false }
    if ($parts.Count -ge 2 -and $parts[1]) {
        $major = ConvertTo-DMInt $parts[1] -Default 0
        if ($major -gt 10) { return $false }
    }
    if ($parts.Count -ge 6 -and $parts[5]) {
        $b = ConvertTo-DMInt $parts[5] -Default 0
        if ($Build -gt 0 -and $b -gt $Build) { return $false }
    }
    return $true
}

function Read-DMInfFile {
    param([string]$Path, [string]$Arch, [int]$Build)
    $sections = Read-DMInfSections -Path $Path
    $strings = New-DMMap
    $stringSections = New-Object System.Collections.Generic.List[string]
    if ($sections.ContainsKey('Strings')) { $stringSections.Add('Strings') }
    foreach ($secName in @($sections.Keys)) {
        if ((Test-DMMatch $secName '^Strings\.') -and -not $stringSections.Contains($secName)) { $stringSections.Add($secName) }
    }
    foreach ($secName in $stringSections) {
        foreach ($l in $sections[$secName]) {
            $kv = Split-DMInfLine $l
            if ($kv.Key -and -not $strings.ContainsKey($kv.Key)) { $strings[$kv.Key] = $kv.Value.Trim().Trim('"') }
        }
    }
    $ver = New-DMMap
    if ($sections.ContainsKey('Version')) {
        foreach ($l in $sections['Version']) {
            $kv = Split-DMInfLine $l
            if ($kv.Key -and -not $ver.ContainsKey($kv.Key)) { $ver[$kv.Key] = $kv.Value }
        }
    }
    $provider = Resolve-DMInfString ([string]$ver['Provider']) $strings
    $class = Resolve-DMInfString ([string]$ver['Class']) $strings
    $driverVer = Resolve-DMInfString ([string]$ver['DriverVer']) $strings
    $dvDate = ''; $dvVersion = ''
    if ($driverVer) {
        $dvParts = $driverVer.Split(',')
        $dvDate = $dvParts[0].Trim()
        if ($dvParts.Count -ge 2) { $dvVersion = $dvParts[1].Trim() }
    }
    $catalog = ''
    foreach ($ck in @(('CatalogFile.NT' + $Arch), 'CatalogFile.NT', 'CatalogFile')) {
        if ($ver.ContainsKey($ck) -and $ver[$ck]) { $catalog = Resolve-DMInfString ([string]$ver[$ck]) $strings; break }
    }
    $folder = [System.IO.Path]::GetDirectoryName($Path)
    $catalogPath = ''
    if ($catalog) { $catalogPath = Join-Path $folder $catalog }

    $modelSections = New-Object System.Collections.Generic.List[string]
    if ($sections.ContainsKey('Manufacturer')) {
        foreach ($l in $sections['Manufacturer']) {
            $kv = Split-DMInfLine $l
            $parts = @($kv.Value.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            if ($parts.Count -eq 0) { continue }
            $base = Resolve-DMInfString $parts[0] $strings
            if (-not $modelSections.Contains($base)) { $modelSections.Add($base) }
            for ($j = 1; $j -lt $parts.Count; $j++) {
                if (Test-DMInfDecoration -Decoration $parts[$j] -Arch $Arch -Build $Build) {
                    $decorated = $base + '.' + $parts[$j]
                    if (-not $modelSections.Contains($decorated)) { $modelSections.Add($decorated) }
                }
            }
        }
    }
    $ids = New-Object System.Collections.Generic.List[string]
    $idNames = New-DMMap
    foreach ($sec in $modelSections) {
        if (-not $sections.ContainsKey($sec)) { continue }
        foreach ($l in $sections[$sec]) {
            $kv = Split-DMInfLine $l
            $vals = $kv.Value.Split(',')
            if ($vals.Count -lt 2) { continue }
            $desc = Resolve-DMInfString $kv.Key $strings
            for ($j = 1; $j -lt $vals.Count; $j++) {
                $hid = ConvertTo-DMUpper ($vals[$j].Trim().Trim('"'))
                if ($hid.Length -eq 0) { continue }
                if (-not $idNames.ContainsKey($hid)) { $idNames[$hid] = $desc; $ids.Add($hid) }
            }
        }
    }
    return [pscustomobject]@{
        InfPath         = $Path
        InfName         = [System.IO.Path]::GetFileName($Path)
        Folder          = $folder
        Provider        = $provider
        Class           = $class
        DriverDate      = $dvDate
        DriverVersion   = $dvVersion
        CatalogFile     = $catalogPath
        HardwareIdCount = $ids.Count
        Ids             = $ids.ToArray()
        IdNames         = $idNames
    }
}

function Get-DMOfflineRepository {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('OfflineRepo')) { return $script:Cache['OfflineRepo'] }
    $path = [string]$script:Opt.DriversPath
    $repo = [pscustomobject]@{ Path = $path; Exists = $false; InfCount = 0; Packages = @(); Errors = @() }
    $script:Cache['OfflineRepo'] = $repo
    if ([string]::IsNullOrEmpty($path) -or -not (Test-Path -LiteralPath $path -PathType Container)) {
        Write-DMLog -Level Info -Action 'OfflineRepo' -Source $path -Result 'Yerel sürücü klasörü yok (opsiyonel)' -Quiet
        return $repo
    }
    $repo.Exists = $true
    $files = @(Get-ChildItem -LiteralPath $path -Recurse -File -Filter '*.inf' -ErrorAction SilentlyContinue)
    $arch = Get-DMOsArch
    $build = $script:SystemBuild
    $pk = New-Object System.Collections.ArrayList
    $errs = New-Object System.Collections.ArrayList
    foreach ($f in $files) {
        try {
            [void]$pk.Add((Read-DMInfFile -Path $f.FullName -Arch $arch -Build $build))
        } catch {
            [void]$errs.Add(($f.FullName + ': ' + $_.Exception.Message))
            Write-DMLog -Level Warning -Action 'OfflineRepo' -Driver $f.Name -Source $f.FullName -Result 'INF ayrıştırılamadı' -ErrorText $_.Exception.Message
        }
    }
    $repo.Packages = $pk.ToArray()
    $repo.Errors = $errs.ToArray()
    $repo.InfCount = $pk.Count
    Write-DMLog -Level Info -Action 'OfflineRepo' -Source $path -Result ('{0} INF okundu' -f $pk.Count) -Quiet
    return $repo
}

function Test-DMPackageSignature {
    # .cat dosyasının Authenticode imzası; yalnızca 'Valid' güvenilir sayılır.
    param($Package)
    $key = 'SIG|' + [string]$Package.InfPath
    if ($script:Cache.ContainsKey($key)) { return $script:Cache[$key] }
    $r = [pscustomobject]@{ Status = 'UnknownError'; Trusted = $false; Signer = ''; IsWhql = $false; CatalogFile = [string]$Package.CatalogFile; Detail = '' }
    if ([string]::IsNullOrEmpty($Package.CatalogFile)) {
        $r.Status = 'NotSigned'
        $r.Detail = 'INF içinde CatalogFile tanımlı değil (imzasız paket).'
    } elseif (-not (Test-Path -LiteralPath $Package.CatalogFile -PathType Leaf)) {
        $r.Status = 'NotSigned'
        $r.Detail = 'Katalog dosyası bulunamadı: ' + $Package.CatalogFile
    } else {
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $Package.CatalogFile -ErrorAction Stop
            $r.Status = [string]$sig.Status
            if ($null -ne $sig.SignerCertificate) { $r.Signer = [string]$sig.SignerCertificate.Subject }
            $r.IsWhql = Test-DMMatch $r.Signer 'Microsoft Windows Hardware Compatibility Publisher|CN=Microsoft Windows\b'
            $r.Trusted = ($r.Status -ceq 'Valid')
            $r.Detail = [string]$sig.StatusMessage
        } catch {
            $r.Status = 'UnknownError'
            $r.Detail = $_.Exception.Message
        }
    }
    $level = 'Info'
    if (-not $r.Trusted) { $level = 'Error' }
    Write-DMLog -Level $level -Action 'Signature' -Driver $Package.InfName -Version $Package.DriverVersion -Source $r.CatalogFile -Result $r.Status -ErrorText $r.Detail -Quiet
    $script:Cache[$key] = $r
    return $r
}

function Find-DMOfflineMatches {
    param([object[]]$Devices)
    $repo = Get-DMOfflineRepository
    $pk = @($repo.Packages)
    if ($pk.Count -eq 0) { return @() }
    $index = New-DMMap
    foreach ($p in $pk) {
        foreach ($id in @($p.Ids)) {
            if (-not $index.ContainsKey($id)) { $index[$id] = New-Object System.Collections.ArrayList }
            [void]$index[$id].Add($p)
        }
    }
    $out = New-Object System.Collections.ArrayList
    foreach ($dev in $Devices) {
        if ($dev.IsVirtual) { continue }
        $best = $null; $bestRank = [int]::MaxValue; $bestId = ''
        $ranked = New-Object System.Collections.ArrayList
        $r = 0
        foreach ($id in @($dev.HardwareIds)) { [void]$ranked.Add(@($id, $r)); $r++ }
        $r = 100
        foreach ($id in @($dev.CompatibleIds)) { [void]$ranked.Add(@($id, $r)); $r++ }
        foreach ($pair in $ranked) {
            $id = [string]$pair[0]; $rank = [int]$pair[1]
            if (-not $index.ContainsKey($id)) { continue }
            foreach ($p in @($index[$id])) {
                $better = $false
                if ($rank -lt $bestRank) { $better = $true }
                elseif ($rank -eq $bestRank -and $null -ne $best) {
                    $c = Compare-DMVersion $p.DriverVersion $best.DriverVersion
                    if ($null -ne $c -and $c -gt 0) { $better = $true }
                }
                if ($better) { $best = $p; $bestRank = $rank; $bestId = $id }
            }
        }
        if ($null -eq $best) { continue }
        $matchType = 'HardwareId'
        if ($bestRank -ge 100) { $matchType = 'CompatibleId' }
        # Cihaza özgü eşleşme: donanım kimliği veya DEV_/PID_ içeren uyumlu kimlik (sınıf geneli CC_ eşleşmeleri değil)
        $specific = ($matchType -ceq 'HardwareId') -or (Test-DMMatch $bestId '(DEV|PID)_[0-9A-F]{4}')
        $comparison = 'Unknown'
        if ([string]::IsNullOrEmpty($dev.DriverVersion)) { $comparison = 'NotInstalled' }
        else {
            $cmp = Compare-DMVersion $best.DriverVersion $dev.DriverVersion
            if ($null -ne $cmp) {
                if ($cmp -gt 0) { $comparison = 'Newer' } elseif ($cmp -eq 0) { $comparison = 'Same' } else { $comparison = 'Older' }
            }
        }
        $needs = $false
        $reason = ''
        if ($dev.IsDisabled) { $reason = 'Cihaz devre dışı (kullanıcı tercihi); dokunulmadı.' }
        elseif ($dev.IsProblem -or $dev.IsMissingDriver) {
            if ($comparison -ceq 'Same' -and $dev.ProblemCode -ne 18) { $reason = 'Aynı sürüm zaten kurulu; yeniden kurulum sorunu çözmez.' }
            elseif ($comparison -ceq 'Older') { $reason = 'Depodaki paket kurulu sürümden eski.' }
            else { $needs = $true; $reason = 'Eksik/problemli cihaz için uygun paket.' }
        } elseif ($specific -and $comparison -ceq 'Newer') {
            $needs = $true; $reason = 'Depoda daha yeni sürüm var.'
        } else {
            $reason = 'Kurulu sürücü güncel veya eşleşme sınıf geneli; dokunulmadı.'
        }
        $modelName = ''
        if ($best.IdNames.ContainsKey($bestId)) { $modelName = [string]$best.IdNames[$bestId] }
        [void]$out.Add([pscustomobject]@{
                Device           = $dev.Name
                InstanceId       = $dev.InstanceId
                Category         = $dev.Category
                ProblemCode      = $dev.ProblemCode
                InfPath          = $best.InfPath
                InfName          = $best.InfName
                Provider         = $best.Provider
                InfVersion       = $best.DriverVersion
                InfDate          = $best.DriverDate
                MatchedId        = $bestId
                MatchType        = $matchType
                DeviceSpecific   = $specific
                ModelName        = $modelName
                InstalledVersion = $dev.DriverVersion
                Comparison       = $comparison
                NeedsInstall     = $needs
                Reason           = $reason
            })
    }
    return $out.ToArray()
}

function Get-DMOfflinePackageByPath {
    param([string]$InfPath)
    foreach ($p in @((Get-DMOfflineRepository).Packages)) { if (Test-DMEqual $p.InfPath $InfPath) { return $p } }
    return $null
}

function Get-DMPnpUtilPath {
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        $sn = Join-Path $env:SystemRoot 'Sysnative\pnputil.exe'
        if (Test-Path -LiteralPath $sn -PathType Leaf) { return $sn }
    }
    return (Join-Path $env:SystemRoot 'System32\pnputil.exe')
}

function Install-DMOfflineItem {
    # pnputil /add-driver <inf> /install ; çıkış kodları: 0 başarılı, 3010 yeniden başlatma, 259 cihaz güncellenmedi
    param($Item)
    if (-not (Test-Path -LiteralPath $Item.InfPath -PathType Leaf)) {
        return (New-DMOpResult -Success $false -Message ('INF bulunamadı: ' + $Item.InfPath))
    }
    $pkg = Get-DMOfflinePackageByPath -InfPath $Item.InfPath
    if ($null -eq $pkg) { return (New-DMOpResult -Success $false -Message 'Paket depoda bulunamadı.') }
    $sig = Test-DMPackageSignature -Package $pkg
    if (-not $sig.Trusted) {
        if ($script:Opt.Force -and $script:Opt.Interactive -and -not $script:Opt.Unattended) {
            Write-DMOut ('  UYARI: {0} imza durumu: {1}. Bu paket GÜVENİLİR DEĞİL.' -f $pkg.InfName, $sig.Status) 'Bad'
            if (-not (Read-DMTypedConfirm -Prompt '  İmzası doğrulanamayan paket yine de kurulsun mu?')) {
                return (New-DMOpResult -Success $false -Blocked $true -Code $sig.Status -Message 'Kullanıcı imzasız/şüpheli paketi onaylamadı.')
            }
            Write-DMLog -Level Critical -Action 'Install' -DeviceName $Item.Device -Driver $pkg.InfName -Version $pkg.DriverVersion -Source 'OfflineRepository' -Result 'Kullanıcı -Force ve yazılı onayla doğrulanamayan paketi kurduruyor' -ErrorText $sig.Status
        } else {
            return (New-DMOpResult -Success $false -Blocked $true -Code $sig.Status -Message ('İmza doğrulanamadı (' + $sig.Status + '); otomatik kurulmadı.'))
        }
    }
    $pnp = Get-DMPnpUtilPath
    $pnpArgs = @('/add-driver', $Item.InfPath, '/install')
    if ($script:SystemBuild -gt 0 -and $script:SystemBuild -lt 14393) { $pnpArgs = @('-i', '-a', $Item.InfPath) }
    $output = ''
    $code = -1
    try {
        $output = (& $pnp @pnpArgs 2>&1 | Out-String)
        $code = $LASTEXITCODE
    } catch {
        return (New-DMOpResult -Success $false -Message ('pnputil çalıştırılamadı: ' + $_.Exception.Message))
    }
    Write-DMLog -Level Info -Action 'PnpUtil' -DeviceName $Item.Device -Driver $pkg.InfName -Version $pkg.DriverVersion -Source 'OfflineRepository' -Result ('ExitCode ' + $code) -ErrorText (Limit-DMText $output 400) -Quiet
    switch ($code) {
        0 { return (New-DMOpResult -Success $true -Code '0' -Message 'pnputil: paket eklendi ve kuruldu') }
        3010 { return (New-DMOpResult -Success $true -RebootRequired $true -Code '3010' -Message 'pnputil: kuruldu, yeniden başlatma gerekli') }
        1641 { return (New-DMOpResult -Success $true -RebootRequired $true -Code '1641' -Message 'pnputil: kuruldu, yeniden başlatma başlatıldı') }
        259 { return (New-DMOpResult -Success $false -NoChange $true -Code '259' -Message 'pnputil: paket DriverStore''a eklendi fakat hiçbir cihaz güncellenmedi (daha iyi eşleşme yok)') }
        default { return (New-DMOpResult -Success $false -Code ([string]$code) -Message ('pnputil başarısız (ExitCode {0}): {1}' -f $code, (Limit-DMText ($output.Trim()) 300))) }
    }
}

#endregion

#region Kurulum planı, restore point, kurulum ve doğrulama

function New-DMInstallPlan {
    # 10-12. adımlar: sınıflandırma, öncelik, kaynak seçimi. "Her şeyi güncelle" yok.
    param([string]$PlanMode = 'Repair')
    $devices = @(Get-DMTargetInventory | Where-Object { -not $_.IsVirtual })
    $targets = New-DMMap
    foreach ($d in $devices) {
        $isTarget = $false
        switch -CaseSensitive ($PlanMode) {
            'Repair' { $isTarget = (($d.IsProblem -and -not $d.IsDisabled) -or $d.IsMissingDriver) }
            'Install' { $isTarget = [bool]$d.IsMissingDriver }
            'Update' { $isTarget = $true }
        }
        if ($d.IsDisabled) { $isTarget = $false }
        if ($isTarget) { $targets[$d.InstanceId] = $d }
    }
    $state = Read-DMState
    $pendingKeys = New-DMMap
    if ($null -ne $state -and $state.PendingVerification) {
        foreach ($p in @($state.PendingVerification)) { if ($p.Key) { $pendingKeys[[string]$p.Key] = $true } }
    }
    $rebootPending = (Test-DMPendingReboot).Pending

    $items = New-Object System.Collections.ArrayList
    $covered = New-DMMap

    # 1. öncelik: Windows Update API
    $wu = $null
    if ($script:Cache.ContainsKey('WUSearch')) { $wu = $script:Cache['WUSearch'] }
    if ($null -ne $wu -and $wu.Success) {
        foreach ($u in @($wu.Updates)) {
            $rel = New-Object System.Collections.ArrayList
            foreach ($iid in @($u.MatchedInstanceIds)) {
                if (-not $targets.ContainsKey($iid)) { continue }
                $d = $targets[$iid]
                if ($d.IsDisabled) { continue }
                $ok = $false
                switch -CaseSensitive ($PlanMode) {
                    'Repair' { $ok = $true }
                    'Install' { $ok = [bool]$d.IsMissingDriver }
                    'Update' { $ok = ($d.IsProblem -or $d.IsMissingDriver -or [string]::IsNullOrEmpty($d.DriverDate) -or [string]::CompareOrdinal($u.DriverDate, $d.DriverDate) -gt 0) }
                }
                if ($ok -and -not $covered.ContainsKey($iid)) { [void]$rel.Add($d) }
            }
            if ($rel.Count -eq 0) { continue }
            $first = $rel[0]
            $anyProblem = @($rel | Where-Object { $_.IsProblem -or $_.IsMissingDriver }).Count -gt 0
            $action = 'Update'
            if ($anyProblem) { $action = 'Install' }
            $key = 'WU:' + $u.UpdateId
            $reason = 'Windows Update (Microsoft imzalı, WHQL) - öncelik 1'
            if ($pendingKeys.ContainsKey($key) -and $rebootPending) {
                $action = 'Skip'; $reason = 'Önceki kurulum yeniden başlatma bekliyor; tekrar kurulmayacak.'
            }
            $devName = $first.Name
            if ($rel.Count -gt 1) { $devName = $devName + (' (+{0})' -f ($rel.Count - 1)) }
            $cat = $first.Category
            if ($cat -ceq 'Unknown' -and $first.HintCategory) { $cat = 'Unknown/' + $first.HintCategory }
            [void]$items.Add([pscustomobject]@{
                    No             = 0
                    Priority       = [int]$first.Priority
                    Category       = $cat
                    Device         = $devName
                    InstanceIds    = [string[]]@($rel | ForEach-Object { $_.InstanceId })
                    ProblemCode    = $first.ProblemCode
                    Action         = $action
                    Source         = 'WindowsUpdate'
                    Driver         = $u.Title
                    Version        = $u.TitleVersion
                    DriverDate     = $u.DriverDate
                    Provider       = $u.Provider
                    Signature      = 'Microsoft (Windows Update)'
                    Reason         = $reason
                    RebootExpected = ($u.RebootBehavior -gt 0)
                    Key            = $key
                    InfPath        = ''
                    UpdateId       = $u.UpdateId
                })
            foreach ($d in $rel) { $covered[$d.InstanceId] = $true }
        }
    }

    # 4. öncelik: kullanıcının sağladığı yerel paket (yalnızca imzalı; WU ile karşılanmayan cihazlar)
    $offMatches = @(Find-DMOfflineMatches -Devices @($targets.Values))
    $script:Cache['OfflineMatches'] = $offMatches
    foreach ($m in $offMatches) {
        if (-not $m.NeedsInstall) { continue }
        if ($covered.ContainsKey($m.InstanceId)) { continue }
        $d = $targets[$m.InstanceId]
        if ($PlanMode -ceq 'Install' -and -not $d.IsMissingDriver) { continue }
        $pkg = Get-DMOfflinePackageByPath -InfPath $m.InfPath
        $sig = Test-DMPackageSignature -Package $pkg
        $action = 'Update'
        if ($d.IsProblem -or $d.IsMissingDriver) { $action = 'Install' }
        $reason = 'Yerel depo (' + $m.MatchType + ' eşleşmesi, imza: ' + $sig.Status + ')'
        if (-not $sig.Trusted) {
            if ($script:Opt.Force -and $script:Opt.Interactive -and -not $script:Opt.Unattended) {
                $reason = 'İMZA DOĞRULANAMADI (' + $sig.Status + '); -Force: kurulumda yazılı onay istenecek'
            } else {
                $action = 'Blocked'; $reason = 'İmza doğrulanamadı (' + $sig.Status + '); otomatik kurulmaz.'
            }
        }
        $key = 'INF:' + $m.InfPath + '|' + $m.InfVersion
        if ($pendingKeys.ContainsKey($key) -and $rebootPending) { $action = 'Skip'; $reason = 'Önceki kurulum yeniden başlatma bekliyor; tekrar kurulmayacak.' }
        $cat = $d.Category
        if ($cat -ceq 'Unknown' -and $d.HintCategory) { $cat = 'Unknown/' + $d.HintCategory }
        [void]$items.Add([pscustomobject]@{
                No             = 0
                Priority       = [int]$d.Priority
                Category       = $cat
                Device         = $d.Name
                InstanceIds    = [string[]]@($d.InstanceId)
                ProblemCode    = $d.ProblemCode
                Action         = $action
                Source         = 'OfflineRepository'
                Driver         = $m.InfName + ' (' + $m.Provider + ')'
                Version        = $m.InfVersion
                DriverDate     = $m.InfDate
                Provider       = $m.Provider
                Signature      = $sig.Status
                Reason         = $reason
                RebootExpected = $false
                Key            = $key
                InfPath        = $m.InfPath
                UpdateId       = ''
            })
        $covered[$d.InstanceId] = $true
    }

    # Otomatik kaynak bulunamayan problemli/eksik cihazlar: yalnızca resmi sayfa önerisi (Manual) veya Skip
    foreach ($d in @($targets.Values)) {
        if ($covered.ContainsKey($d.InstanceId)) { continue }
        if (-not ($d.IsProblem -or $d.IsMissingDriver)) { continue }
        $action = 'Manual'
        $source = 'Manual'
        $reason = Get-DMManualRecommendation -Dev $d
        if ($d.IsDisabled) { $action = 'Skip'; $source = 'None'; $reason = 'Cihaz devre dışı (Code 22, kullanıcı tercihi); dokunulmadı.' }
        elseif ($d.ProblemCode -eq 24) { $action = 'Skip'; $source = 'None'; $reason = 'Cihaz fiziksel olarak bağlı/mevcut değil (Code 24); sürücü işlemi gerekmiyor.' }
        $cat = $d.Category
        if ($cat -ceq 'Unknown' -and $d.HintCategory) { $cat = 'Unknown/' + $d.HintCategory }
        [void]$items.Add([pscustomobject]@{
                No             = 0
                Priority       = [int]$d.Priority
                Category       = $cat
                Device         = $d.Name
                InstanceIds    = [string[]]@($d.InstanceId)
                ProblemCode    = $d.ProblemCode
                Action         = $action
                Source         = $source
                Driver         = ''
                Version        = ''
                DriverDate     = ''
                Provider       = ''
                Signature      = ''
                Reason         = $reason
                RebootExpected = $false
                Key            = 'MANUAL:' + $d.InstanceId
                InfPath        = ''
                UpdateId       = ''
            })
    }

    $sorted = @($items | Sort-Object -Property Priority, Category, Device)
    $n = 1
    foreach ($it in $sorted) { $it.No = $n; $n++ }
    Write-DMLog -Level Info -Action 'Plan' -Result ('{0} plan: {1} kalem ({2} kurulum/güncelleme)' -f $PlanMode, $sorted.Count, @($sorted | Where-Object { $_.Action -ceq 'Install' -or $_.Action -ceq 'Update' }).Count) -Quiet
    $script:LastPlan = $sorted
    return $sorted
}

function Show-DMPlan {
    param([object[]]$Plan, [string]$Title = 'SÜRÜCÜ KURULUM PLANI')
    Write-DMSection $Title
    if ($null -eq $Plan -or $Plan.Count -eq 0) {
        Write-DMOut '  Plan boş: kurulacak veya onarılacak sürücü yok. Doğru çalışan cihazlara dokunulmayacak.' 'Good'
        return
    }
    $rows = @($Plan | Select-Object No, Priority, Category,
        @{ Name = 'Device'; Expression = { Limit-DMText $_.Device 42 } }, Action, Source,
        @{ Name = 'Driver'; Expression = { Limit-DMText $_.Driver 40 } }, Version,
        @{ Name = 'Reason'; Expression = { Limit-DMText $_.Reason 70 } })
    Write-DMTable -Rows $rows -Property No, Priority, Category, Device, Action, Source, Driver, Version, Reason
    $act = @($Plan | Where-Object { $_.Action -ceq 'Install' -or $_.Action -ceq 'Update' }).Count
    $man = @($Plan | Where-Object { $_.Action -ceq 'Manual' }).Count
    $blk = @($Plan | Where-Object { $_.Action -ceq 'Blocked' }).Count
    $skp = @($Plan | Where-Object { $_.Action -ceq 'Skip' }).Count
    Write-DMOut ('  Otomatik: {0} | Manuel (resmi sayfa): {1} | Engellendi (imza): {2} | Atlandı: {3}' -f $act, $man, $blk, $skp) 'Head'
    foreach ($p in @($Plan | Where-Object { $_.Action -ceq 'Manual' })) {
        Write-DMOut ('  [{0}] {1}: {2}' -f $p.No, (Limit-DMText $p.Device 50), $p.Reason) 'Dim'
    }
}

function Get-DMRestorePoints {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('RestorePoints')) { return $script:Cache['RestorePoints'] }
    $raw = @()
    $ok = $true
    try {
        if (Get-Command -Name 'Get-ComputerRestorePoint' -ErrorAction SilentlyContinue) {
            $raw = @(Get-ComputerRestorePoint -ErrorAction Stop)
        } else {
            $raw = @(Get-CimInstance -Namespace 'root/default' -ClassName 'SystemRestore' -ErrorAction Stop)
        }
    } catch {
        $ok = $false
        Write-DMLog -Level Info -Action 'RestorePoint' -Result 'Geri yükleme noktaları okunamadı (yönetici gerekebilir)' -ErrorText $_.Exception.Message -Quiet
    }
    $list = New-Object System.Collections.ArrayList
    foreach ($rp in $raw) {
        $ct = Get-DMProp $rp 'CreationTime'
        $dt = $null
        if ($ct -is [datetime]) { $dt = $ct } else { $dt = ConvertFrom-DMWmiDate ([string]$ct) }
        [void]$list.Add([pscustomobject]@{ Sequence = (ConvertTo-DMInt (Get-DMProp $rp 'SequenceNumber')); Description = [string](Get-DMProp $rp 'Description'); CreationTime = $dt })
    }
    $script:Cache['RestorePointsQueryOk'] = $ok
    $arr = $list.ToArray()
    $script:Cache['RestorePoints'] = $arr
    return $arr
}

function Get-DMRestorePointStatus {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('RestorePointStatus')) { return $script:Cache['RestorePointStatus'] }
    $enabled = $false
    $policyDisabled = $false
    $freq = 1440
    try {
        $pol = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore' -ErrorAction Stop
        if ((ConvertTo-DMInt (Get-DMProp $pol 'DisableSR')) -eq 1) { $policyDisabled = $true }
    } catch { Write-Verbose 'SystemRestore ilkesi yok.' }
    $stateKnown = $false
    try {
        $spp = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SPP\Clients' -ErrorAction Stop
        $stateKnown = $true
        if (Get-DMProp $spp '{09F7EDC5-294E-4180-AF6A-FB0E6A0E9513}') { $enabled = $true }
    } catch { Write-Verbose 'SPP\Clients okunamadı.' }
    try {
        $sr = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -ErrorAction Stop
        if ($null -ne $sr.PSObject.Properties['RPSessionInterval']) { $stateKnown = $true }
        if ((ConvertTo-DMInt (Get-DMProp $sr 'RPSessionInterval')) -ge 1) { $enabled = $true }
        $fv = $sr.PSObject.Properties['SystemRestorePointCreationFrequency']
        if ($null -ne $fv) { $freq = ConvertTo-DMInt $fv.Value -Default 1440 }
    } catch { Write-Verbose 'SystemRestore anahtarı okunamadı.' }
    if ($policyDisabled) { $enabled = $false }
    $points = @(Get-DMRestorePoints -Refresh:$Refresh)
    $now = Get-Date
    $last = @($points | Where-Object { $null -ne $_.CreationTime } | Sort-Object -Property CreationTime -Descending) | Select-Object -First 1
    $own = @($points | Where-Object { $null -ne $_.CreationTime -and $_.CreationTime -gt $now.AddHours(-24) -and (Test-DMMatch $_.Description 'KaanUtil|DriverManager') }) | Select-Object -First 1
    $throttled = $false
    if ($null -ne $last -and $freq -gt 0 -and $last.CreationTime -gt $now.AddMinutes(-1 * $freq)) { $throttled = $true }
    if ($policyDisabled) { $stateKnown = $true }
    $status = [pscustomobject]@{
        Enabled          = $enabled
        StateKnown       = $stateKnown
        PolicyDisabled   = $policyDisabled
        FrequencyMinutes = $freq
        QueryOk          = [bool]$script:Cache['RestorePointsQueryOk']
        PointCount       = $points.Count
        LastPoint        = ''
        LastDescription  = ''
        RecentOwnPoint   = ($null -ne $own)
        RecentOwnTime    = ''
        Throttled        = $throttled
    }
    if ($null -ne $last) { $status.LastPoint = Format-DMDateTime $last.CreationTime; $status.LastDescription = $last.Description }
    if ($null -ne $own) { $status.RecentOwnTime = Format-DMDateTime $own.CreationTime }
    $script:Cache['RestorePointStatus'] = $status
    return $status
}

function New-DMRestorePoint {
    $desc = 'KaanUtil DriverManager ' + $script:RunStamp
    $rpErr = ''
    Write-DMOut '  Geri yükleme noktası oluşturuluyor (bu işlem bir dakika sürebilir)...' 'Info'
    try {
        if (Get-Command -Name 'Checkpoint-Computer' -ErrorAction SilentlyContinue) {
            Checkpoint-Computer -Description $desc -RestorePointType 'DEVICE_DRIVER_INSTALL' -ErrorAction Stop -WarningAction SilentlyContinue
        } else {
            $cr = Invoke-CimMethod -Namespace 'root/default' -ClassName 'SystemRestore' -MethodName 'CreateRestorePoint' -Arguments @{ Description = $desc; RestorePointType = [uint32]10; EventType = [uint32]100 } -ErrorAction Stop
            $rv = ConvertTo-DMInt (Get-DMProp $cr 'ReturnValue')
            if ($rv -ne 0) { $rpErr = 'CreateRestorePoint ReturnValue ' + $rv }
        }
    } catch {
        $rpErr = $_.Exception.Message
    }
    # Başarı yalnızca yeniden sorgulayarak doğrulanır
    $points = @(Get-DMRestorePoints -Refresh)
    $found = @($points | Where-Object { Test-DMEqual $_.Description $desc })
    $created = ($found.Count -gt 0)
    $null = Get-DMRestorePointStatus -Refresh
    if ($created) {
        Write-DMLog -Level Info -Action 'RestorePoint' -Result ('Oluşturuldu ve doğrulandı: ' + $desc) -Quiet
    } else {
        if (-not $rpErr) { $rpErr = 'Nokta oluşturma sonrası doğrulanamadı (Windows 24 saat sınırı veya hizmet durumu).' }
        Write-DMLog -Level Warning -Action 'RestorePoint' -Result 'Geri yükleme noktası doğrulanamadı' -ErrorText $rpErr
    }
    return [pscustomobject]@{ Created = $created; Description = $desc; ErrorText = $rpErr }
}

function Invoke-DMRestorePointStep {
    # 14. adım: kurulum öncesi geri yükleme noktası teklif et. $false dönerse kurulum iptal edilir.
    $status = Get-DMRestorePointStatus -Refresh
    $info = [pscustomobject]@{ Requested = $false; Created = $false; Reused = $false; Description = ''; Note = '' }
    $script:Cache['RestorePointInfo'] = $info
    $want = $false
    if ($script:Opt.CreateRestorePoint) { $want = $true }
    elseif ($script:Opt.Unattended) { $want = [bool]$script:Opt.CreateRestorePointUnattended }
    else { $want = Read-DMYesNo -Prompt 'Driver kurulumu öncesi geri yükleme noktası oluşturulsun mu?' -Default $true }
    if (-not $want) {
        $info.Note = 'İstenmedi (kullanıcı/yapılandırma).'
        Write-DMLog -Level Info -Action 'RestorePoint' -Result $info.Note -Quiet
        return $true
    }
    $info.Requested = $true
    if ($status.StateKnown -and -not $status.Enabled) {
        $info.Note = 'Sistem Geri Yükleme kapalı; ayar değiştirilmedi.'
        Write-DMLog -Level Warning -Action 'RestorePoint' -Result $info.Note
        if ($script:Opt.Unattended) { return $true }
        return (Read-DMYesNo -Prompt 'Geri yükleme noktası OLMADAN kuruluma devam edilsin mi?' -Default $false)
    }
    if ($status.RecentOwnPoint) {
        $info.Reused = $true
        $info.Note = 'Son 24 saatte KaanUtil/DriverManager geri yükleme noktası var (' + $status.RecentOwnTime + '); yenisi oluşturulmadı.'
        Write-DMOut ('  ' + $info.Note) 'Good'
        Write-DMLog -Level Info -Action 'RestorePoint' -Result $info.Note -Quiet
        return $true
    }
    if ($status.Throttled) {
        $info.Reused = $true
        $info.Note = ('Son {0} dakika içinde bir geri yükleme noktası var ({1}); Windows sınırı nedeniyle yenisi oluşturulmadı, mevcut nokta kullanılabilir.' -f $status.FrequencyMinutes, $status.LastPoint)
        Write-DMOut ('  ' + $info.Note) 'Warn'
        Write-DMLog -Level Info -Action 'RestorePoint' -Result $info.Note -Quiet
        return $true
    }
    $r = New-DMRestorePoint
    $info.Description = $r.Description
    if ($r.Created) {
        $info.Created = $true
        $info.Note = 'Oluşturuldu ve doğrulandı.'
        Write-DMOut ('  Geri yükleme noktası oluşturuldu: ' + $r.Description) 'Good'
        return $true
    }
    $info.Note = 'Oluşturulamadı: ' + $r.ErrorText
    if ($script:Opt.Unattended) { return $true }
    return (Read-DMYesNo -Prompt 'Geri yükleme noktası oluşturulamadı. Yine de kuruluma devam edilsin mi?' -Default $false)
}

function Get-DMDeviceLiveStatus {
    # Kurulum sonrası cihazı yeniden sorgular (önbellek kullanılmaz).
    param([string]$InstanceId)
    $code = -1
    $status = ''
    $found = $false
    $wqlId = $InstanceId.Replace('\', '\\').Replace("'", "\'")
    try {
        if (Get-Command -Name 'Get-PnpDevice' -ErrorAction SilentlyContinue) {
            $d = Get-PnpDevice -InstanceId $InstanceId -ErrorAction Stop | Select-Object -First 1
            if ($null -ne $d) {
                $found = $true
                $code = ConvertTo-DMInt (Get-DMProp $d 'ConfigManagerErrorCode')
                if ($code -eq 0) { $pc = ConvertTo-DMInt (Get-DMProp $d 'Problem'); if ($pc -gt 0) { $code = $pc } }
                $status = [string](Get-DMProp $d 'Status')
            }
        }
    } catch { Write-Verbose ('Get-PnpDevice başarısız: ' + $_.Exception.Message) }
    if (-not $found) {
        try {
            $e = @(Get-CimInstance -ClassName 'Win32_PnPEntity' -Filter ("PNPDeviceID='" + $wqlId + "'") -ErrorAction Stop) | Select-Object -First 1
            if ($null -ne $e) { $found = $true; $code = ConvertTo-DMInt (Get-DMProp $e 'ConfigManagerErrorCode'); $status = [string](Get-DMProp $e 'Status') }
        } catch { Write-Verbose ('Win32_PnPEntity sorgusu başarısız: ' + $_.Exception.Message) }
    }
    $ver = ''
    $provider = ''
    try {
        $s = @(Get-CimInstance -ClassName 'Win32_PnPSignedDriver' -Filter ("DeviceID='" + $wqlId + "'") -ErrorAction Stop) | Select-Object -First 1
        if ($null -ne $s) { $ver = [string](Get-DMProp $s 'DriverVersion'); $provider = [string](Get-DMProp $s 'DriverProviderName') }
    } catch { Write-Verbose ('Win32_PnPSignedDriver sorgusu başarısız: ' + $_.Exception.Message) }
    return [pscustomobject]@{ InstanceId = $InstanceId; Found = $found; ProblemCode = $code; Status = $status; DriverVersion = $ver; Provider = $provider }
}

function Test-DMInstallVerification {
    # 18. adım: kurulum sonrası cihaz durumu yeniden sorgulanır; doğrulanmadan başarı sayılmaz.
    param($Item)
    Start-Sleep -Seconds 3
    $statuses = New-Object System.Collections.ArrayList
    $versionChanged = $false
    $beforeProblem = $false
    foreach ($id in @($Item.InstanceIds)) {
        $before = Get-DMDeviceByInstanceId -InstanceId $id
        $now = Get-DMDeviceLiveStatus -InstanceId $id
        [void]$statuses.Add($now)
        if ($null -ne $before) {
            if ($before.IsProblem -or ($before.IsMissingDriver -and -not $before.IsBasicDisplay)) { $beforeProblem = $true }
            if ($now.DriverVersion -and -not (Test-DMEqual $now.DriverVersion $before.DriverVersion)) { $versionChanged = $true }
        }
    }
    $allOk = ($statuses.Count -gt 0) -and (@($statuses | Where-Object { $_.ProblemCode -ne 0 }).Count -eq 0)
    $text = (@($statuses | ForEach-Object { 'Code ' + $_.ProblemCode + ' v' + $_.DriverVersion }) -join '; ')
    return [pscustomobject]@{ AllOk = $allOk; VersionChanged = $versionChanged; BeforeProblem = $beforeProblem; Verified = ($allOk -and ($beforeProblem -or $versionChanged)); Text = $text; NewVersion = (@($statuses | ForEach-Object { $_.DriverVersion }) -join ', ') }
}

function Add-DMResult {
    param($Item, [string]$Outcome, [bool]$Verified, [bool]$RebootRequired, [string]$Code, [string]$Message)
    $level = 'Info'
    if (@('Failed', 'NotResolved') -contains $Outcome) { $level = 'Error' }
    elseif (@('Blocked', 'PendingReboot', 'NoDeviceUpdated', 'NotApplied') -contains $Outcome) { $level = 'Warning' }
    $r = [pscustomobject]@{
        Time           = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $script:Inv)
        No             = $Item.No
        Device         = $Item.Device
        Category       = $Item.Category
        Action         = $Item.Action
        Source         = $Item.Source
        Driver         = $Item.Driver
        Version        = $Item.Version
        Outcome        = $Outcome
        Verified       = $Verified
        RebootRequired = $RebootRequired
        Code           = $Code
        Message        = $Message
        InstanceIds    = [string[]]@($Item.InstanceIds)
        Key            = $Item.Key
    }
    [void]$script:Results.Add($r)
    Write-DMLog -Level $level -Action ('Install:' + $Item.Action) -DeviceName $Item.Device -Driver $Item.Driver -Version $Item.Version -Source $Item.Source -Result $Outcome -ErrorText ($Code + ' ' + $Message).Trim() -Quiet
    return $r
}

function Invoke-DMInstallPlan {
    # 15-18. adımlar: kurulum, reboot tespiti, doğrulama. Bir sürücü başarısız olursa diğerleri devam eder.
    param([object[]]$Plan)
    foreach ($p in @($Plan | Where-Object { @('Manual', 'Skip', 'Blocked') -contains $_.Action })) {
        $script:Stats.Skipped++
        $outcome = 'Skipped'
        if ($p.Action -ceq 'Blocked') { $outcome = 'Blocked' }
        $null = Add-DMResult -Item $p -Outcome $outcome -Verified $false -RebootRequired $false -Code '' -Message $p.Reason
    }
    $actionable = @($Plan | Where-Object { $_.Action -ceq 'Install' -or $_.Action -ceq 'Update' })
    $total = $actionable.Count
    $i = 0
    foreach ($item in $actionable) {
        $i++
        Write-DMOut ''
        Write-DMOut ('[{0}/{1}] {2} -> {3} ({4})' -f $i, $total, $item.Device, (Limit-DMText $item.Driver 60), $item.Source) 'Head'
        # Mevcut aktif oem*.inf surucusu varsa uzerine yazmadan once yedekle
        try {
            $invList = @(Get-DMInventory)
            $targetIds = @($item.MatchedInstanceIds)
            if ($targetIds.Count -eq 0 -and $item.InstanceId) { $targetIds = @($item.InstanceId) }
            $oemInfs = @($invList | Where-Object { $targetIds -contains $_.InstanceId -and $_.InfName -match '^oem\d+\.inf$' } | Select-Object -ExpandProperty InfName -Unique)
            if ($oemInfs.Count -gt 0) {
                $pnp = Get-DMPnpUtilPath
                $drvBackupRoot = Join-Path $script:StateDir ('DriverBackups\' + $script:RunStamp)
                if (-not (Test-Path -LiteralPath $drvBackupRoot)) { $null = New-Item -Path $drvBackupRoot -ItemType Directory -Force }
                foreach ($oemInf in $oemInfs) {
                    $expOut = (& $pnp '/export-driver' $oemInf $drvBackupRoot 2>&1 | Out-String)
                    $expCode = $LASTEXITCODE
                    if ($expCode -eq 0) {
                        Write-DMLog -Level Info -Action 'DriverBackup' -DeviceName $item.Device -Driver $oemInf -Source 'pnputil' -Result ('Yedeklendi: ' + $drvBackupRoot) -Quiet
                    } else {
                        Write-DMLog -Level Warning -Action 'DriverBackup' -DeviceName $item.Device -Driver $oemInf -Source 'pnputil' -Result ('ExitCode ' + $expCode) -ErrorText (Limit-DMText $expOut.Trim() 200)
                    }
                }
            }
        } catch {
            Write-DMLog -Level Warning -Action 'DriverBackup' -DeviceName $item.Device -Result 'Mevcut oem*.inf yedeklenemedi' -ErrorText $_.Exception.Message
        }
        $op = $null
        try {
            if ($item.Source -ceq 'WindowsUpdate') { $op = Install-DMWindowsUpdateItem -Item $item }
            else { $op = Install-DMOfflineItem -Item $item }
        } catch {
            $op = New-DMOpResult -Success $false -Code (Get-DMHResultText $_.Exception) -Message $_.Exception.Message
        }
        if (-not $op.Success) {
            if ($op.NoChange) {
                $script:Stats.Skipped++
                $null = Add-DMResult -Item $item -Outcome 'NoDeviceUpdated' -Verified $false -RebootRequired $false -Code $op.Code -Message $op.Message
                Write-DMOut ('  Atlandı: ' + $op.Message) 'Warn'
            } elseif ($op.Blocked) {
                $script:Stats.Skipped++
                $null = Add-DMResult -Item $item -Outcome 'Blocked' -Verified $false -RebootRequired $false -Code $op.Code -Message $op.Message
                Write-DMOut ('  Engellendi: ' + $op.Message) 'Warn'
            } else {
                $script:Stats.Failed++
                $null = Add-DMResult -Item $item -Outcome 'Failed' -Verified $false -RebootRequired $op.RebootRequired -Code $op.Code -Message $op.Message
                Write-DMOut ('  BAŞARISIZ: ' + $op.Message) 'Bad'
            }
            continue
        }
        if ($op.RebootRequired) { $script:Stats.RebootRequired = $true }
        $v = Test-DMInstallVerification -Item $item
        if ($v.Verified) {
            if ($item.Action -ceq 'Update') { $script:Stats.Updated++ } else { $script:Stats.Installed++ }
            $outcome = 'Installed'
            if ($item.Action -ceq 'Update') { $outcome = 'Updated' }
            $null = Add-DMResult -Item $item -Outcome $outcome -Verified $true -RebootRequired $op.RebootRequired -Code $op.Code -Message ($op.Message + '; doğrulandı: ' + $v.Text)
            Write-DMOut ('  Doğrulandı: cihaz çalışıyor (' + $v.Text + ')') 'Good'
        } elseif ($op.RebootRequired) {
            $script:Stats.PendingVerify++
            $null = Add-DMResult -Item $item -Outcome 'PendingReboot' -Verified $false -RebootRequired $true -Code $op.Code -Message ($op.Message + '; yeniden başlatma sonrası doğrulanacak (' + $v.Text + ')')
            Write-DMOut '  Kuruldu; yeniden başlatma sonrası doğrulanacak (-Resume).' 'Warn'
        } elseif ($v.AllOk -and -not $v.BeforeProblem -and -not $v.VersionChanged) {
            $script:Stats.Skipped++
            $null = Add-DMResult -Item $item -Outcome 'NotApplied' -Verified $false -RebootRequired $false -Code $op.Code -Message ('Kurulum raporlandı fakat sürücü sürümü değişmedi (' + $v.Text + ')')
            Write-DMOut '  Sürücü sürümü değişmedi; cihaz zaten çalışıyor.' 'Warn'
        } else {
            $script:Stats.Failed++
            $null = Add-DMResult -Item $item -Outcome 'NotResolved' -Verified $false -RebootRequired $false -Code $op.Code -Message ('Kurulum raporlandı fakat cihaz hâlâ sorunlu (' + $v.Text + ')')
            Write-DMOut ('  Kurulum sonrası cihaz hâlâ sorunlu: ' + $v.Text) 'Bad'
        }
    }
}

function Invoke-DMDeviceRescan {
    # Donanım değişikliklerini tara (Aygıt Yöneticisi'ndeki eşdeğer işlem); DriverStore'daki uygun sürücüler kullanılabilir.
    if ($script:SystemBuild -lt 19041) {
        Write-DMLog -Level Info -Action 'Rescan' -Result 'pnputil /scan-devices bu Windows sürümünde yok' -Quiet
        return
    }
    try {
        Write-DMOut '  Donanım değişiklikleri taranıyor (pnputil /scan-devices)...' 'Info'
        $pnp = Get-DMPnpUtilPath
        $null = (& $pnp '/scan-devices' 2>&1 | Out-String)
        $code = $LASTEXITCODE
        Write-DMLog -Level Info -Action 'Rescan' -Result ('pnputil /scan-devices ExitCode ' + $code) -Quiet
        Start-Sleep -Seconds 3
        Clear-DMDeviceCache
    } catch {
        Write-DMLog -Level Warning -Action 'Rescan' -Result 'Donanım taraması başarısız' -ErrorText $_.Exception.Message
    }
}

function Show-DMRebootNotice {
    $pr = Test-DMPendingReboot
    if (-not $pr.Pending) { return }
    Write-DMOut ''
    Write-DMOut ('Yeniden başlatma gerekiyor (' + ($pr.Reasons -join ', ') + ').') 'Warn'
    Write-DMOut 'Yeniden başlattıktan sonra doğrulama için:  .\DriverManager.ps1 -Resume' 'Warn'
    if ($script:Opt.NoReboot) {
        Write-DMOut '-NoReboot: yeniden başlatma yapılmayacak.' 'Dim'
    } elseif ($script:Opt.Unattended) {
        Write-DMOut 'Unattended mod: otomatik yeniden başlatma yapılmaz. Uygun olduğunuzda yeniden başlatın (ör. planlamak için: shutdown /r /t 600).' 'Dim'
    } else {
        Write-DMOut 'Script otomatik yeniden başlatma yapmaz; işlerinizi kaydedip kendiniz yeniden başlatın.' 'Dim'
    }
}

#endregion

#region State (reboot sonrası devam) ve ayarlar

function Read-DMState {
    if (-not (Test-Path -LiteralPath $script:StateFile -PathType Leaf)) { return $null }
    try {
        $json = [System.IO.File]::ReadAllText($script:StateFile, $script:Utf8NoBom)
        if ([string]::IsNullOrWhiteSpace($json)) { return $null }
        return ($json | ConvertFrom-Json)
    } catch {
        Write-DMLog -Level Warning -Action 'State' -Result 'State dosyası okunamadı' -ErrorText $_.Exception.Message
        return $null
    }
}

function Save-DMState {
    param($State)
    if ($script:Opt.DryRun) { return }
    try {
        if (-not (Test-Path -LiteralPath $script:StateDir -PathType Container)) { $null = New-Item -ItemType Directory -Path $script:StateDir -Force -ErrorAction Stop }
        $json = $State | ConvertTo-Json -Depth 6
        [System.IO.File]::WriteAllText($script:StateFile, $json, $script:Utf8NoBom)
        Write-DMLog -Level Info -Action 'State' -Source $script:StateFile -Result 'State kaydedildi' -Quiet
    } catch {
        Write-DMLog -Level Error -Action 'State' -Result 'State kaydedilemedi' -ErrorText $_.Exception.Message
    }
}

function Get-DMProblemSnapshot {
    return @(Get-DMInventory | Where-Object { ($_.IsProblem -or $_.IsMissingDriver) -and -not $_.IsVirtual } | ForEach-Object {
            [pscustomobject]@{ InstanceId = $_.InstanceId; Name = $_.Name; ProblemCode = $_.ProblemCode; Kind = $_.Kind }
        })
}

function Update-DMStateAfterInstall {
    param([string]$RunMode)
    $old = Read-DMState
    $history = New-Object System.Collections.ArrayList
    if ($null -ne $old -and $old.History) { foreach ($h in @($old.History)) { [void]$history.Add($h) } }
    foreach ($r in $script:Results) {
        [void]$history.Add([pscustomobject]@{ Time = $r.Time; Key = $r.Key; Device = $r.Device; Source = $r.Source; Version = $r.Version; Outcome = $r.Outcome })
    }
    while ($history.Count -gt 200) { $history.RemoveAt(0) }
    $pending = New-Object System.Collections.ArrayList
    $keys = New-DMMap
    foreach ($r in @($script:Results | Where-Object { $_.Outcome -ceq 'PendingReboot' })) {
        $keys[[string]$r.Key] = $true
        [void]$pending.Add([pscustomobject]@{ Key = $r.Key; Device = $r.Device; InstanceIds = [string[]]$r.InstanceIds; Source = $r.Source; Driver = $r.Driver; Version = $r.Version; Time = $r.Time })
    }
    if ($null -ne $old -and $old.PendingVerification) {
        foreach ($p in @($old.PendingVerification)) {
            if ($p.Key -and -not $keys.ContainsKey([string]$p.Key)) { $keys[[string]$p.Key] = $true; [void]$pending.Add($p) }
        }
    }
    $state = [pscustomobject]@{
        SchemaVersion       = 1
        Tool                = $script:ToolName
        ToolVersion         = $script:ToolVersion
        ComputerName        = [string]$env:COMPUTERNAME
        LastRun             = (Get-Date).ToString('o', $script:Inv)
        LastMode            = $RunMode
        RebootRequired      = [bool](Test-DMPendingReboot).Pending
        PendingVerification = $pending.ToArray()
        ProblemDevices      = @(Get-DMProblemSnapshot)
        History             = $history.ToArray()
    }
    Save-DMState -State $state
}

function Get-DMDefaultSettings {
    return [pscustomobject]@{ Offline = $false; DriversPath = ''; NoReboot = $false; ExportJson = $false; ExportHtml = $false; CreateRestorePointUnattended = $false }
}

function Read-DMSettings {
    $s = Get-DMDefaultSettings
    if (-not (Test-Path -LiteralPath $script:SettingsFile -PathType Leaf)) { return $s }
    try {
        $j = [System.IO.File]::ReadAllText($script:SettingsFile, $script:Utf8NoBom) | ConvertFrom-Json
        foreach ($p in $s.PSObject.Properties) {
            $jp = $j.PSObject.Properties[$p.Name]
            if ($null -eq $jp -or $null -eq $jp.Value) { continue }
            if ($p.Value -is [bool]) { $p.Value = [bool]$jp.Value } else { $p.Value = [string]$jp.Value }
        }
    } catch {
        Write-Warning ('Ayar dosyası okunamadı, varsayılanlar kullanılacak: ' + $_.Exception.Message)
    }
    return $s
}

function Save-DMSettings {
    param($Settings)
    try {
        if (-not (Test-Path -LiteralPath $script:StateDir -PathType Container)) { $null = New-Item -ItemType Directory -Path $script:StateDir -Force -ErrorAction Stop }
        [System.IO.File]::WriteAllText($script:SettingsFile, ($Settings | ConvertTo-Json -Depth 3), $script:Utf8NoBom)
        Write-DMOut ('  Ayarlar kaydedildi: ' + $script:SettingsFile) 'Good'
        Write-DMLog -Level Info -Action 'Settings' -Source $script:SettingsFile -Result 'Kaydedildi' -Quiet
    } catch {
        Write-DMLog -Level Error -Action 'Settings' -Result 'Ayarlar kaydedilemedi' -ErrorText $_.Exception.Message
    }
}

#endregion

#region DriverStore analizi (salt okunur) ve opsiyonel temizlik

function ConvertFrom-DMPnpUtilBlock {
    # pnputil çıktısı yerelleştirilmiş olabilir; etiketler yerine değer desenleri kullanılır.
    param([string[]]$Lines)
    $vals = New-Object System.Collections.Generic.List[string]
    foreach ($l in $Lines) {
        $i = $l.IndexOf(':')
        if ($i -lt 0) { continue }
        $vals.Add($l.Substring($i + 1).Trim())
    }
    $pubIdx = -1
    for ($i = 0; $i -lt $vals.Count; $i++) { if (Test-DMMatch $vals[$i] '^oem\d+\.inf$') { $pubIdx = $i; break } }
    if ($pubIdx -lt 0) { return $null }
    $origIdx = -1
    for ($i = $pubIdx + 1; $i -lt $vals.Count; $i++) { if (Test-DMMatch $vals[$i] '\.inf$') { $origIdx = $i; break } }
    $guidIdx = -1
    for ($i = $pubIdx + 1; $i -lt $vals.Count; $i++) { if (Test-DMMatch $vals[$i] '^\{[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}$') { $guidIdx = $i; break } }
    $start = [Math]::Max($pubIdx, [Math]::Max($origIdx, $guidIdx)) + 1
    $verIdx = -1
    for ($i = $start; $i -lt $vals.Count; $i++) { if (Test-DMMatch $vals[$i] '^\S+\s+\d+(\.\d+){1,3}$') { $verIdx = $i; break } }
    $provider = ''
    if ($origIdx -ge 0 -and ($origIdx + 1) -lt $vals.Count -and ($origIdx + 1) -ne $guidIdx) { $provider = $vals[$origIdx + 1] }
    $className = ''
    if ($guidIdx -gt 0 -and ($guidIdx - 1) -gt ($origIdx + 1)) { $className = $vals[$guidIdx - 1] }
    $date = ''; $version = ''
    if ($verIdx -ge 0) {
        $tokens = [regex]::Split($vals[$verIdx].Trim(), '\s+')
        $date = $tokens[0]
        $version = $tokens[$tokens.Count - 1]
    }
    $signer = ''
    if ($verIdx -ge 0 -and ($verIdx + 1) -lt $vals.Count) { $signer = $vals[$verIdx + 1] }
    $orig = ''
    if ($origIdx -ge 0) { $orig = $vals[$origIdx] }
    $guid = ''
    if ($guidIdx -ge 0) { $guid = $vals[$guidIdx].ToUpperInvariant() }
    return [pscustomobject]@{ PublishedName = $vals[$pubIdx]; OriginalName = $orig; Provider = $provider; ClassName = $className; ClassGuid = $guid; DriverDate = $date; DriverVersion = $version; Signer = $signer }
}

function Get-DMDriverStorePackages {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('DriverStore')) { return $script:Cache['DriverStore'] }
    $res = [pscustomobject]@{ Success = $false; ErrorText = ''; Packages = @() }
    try {
        $pnp = Get-DMPnpUtilPath
        $lines = @(& $pnp '/enum-drivers' 2>&1 | ForEach-Object { [string]$_ })
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            $res.ErrorText = ('pnputil /enum-drivers ExitCode {0} (yönetici gerekebilir): {1}' -f $code, (Limit-DMText (($lines -join ' ').Trim()) 200))
        } else {
            $blocks = New-Object System.Collections.ArrayList
            $cur = New-Object System.Collections.ArrayList
            foreach ($l in $lines) {
                if ([string]::IsNullOrWhiteSpace($l)) {
                    if ($cur.Count -gt 0) { [void]$blocks.Add([string[]]$cur.ToArray()); $cur.Clear() }
                    continue
                }
                [void]$cur.Add($l)
            }
            if ($cur.Count -gt 0) { [void]$blocks.Add([string[]]$cur.ToArray()) }
            $pk = New-Object System.Collections.ArrayList
            foreach ($b in $blocks) {
                $pkg = ConvertFrom-DMPnpUtilBlock -Lines $b
                if ($null -ne $pkg) { [void]$pk.Add($pkg) }
            }
            $res.Packages = $pk.ToArray()
            $res.Success = $true
        }
    } catch {
        $res.ErrorText = 'pnputil çalıştırılamadı: ' + $_.Exception.Message
    }
    if (-not $res.Success) { Write-DMLog -Level Warning -Action 'DriverStore' -Result 'DriverStore listelenemedi' -ErrorText $res.ErrorText }
    $script:Cache['DriverStore'] = $res
    return $res
}

function Get-DMDriverStoreAnalysis {
    param([switch]$Refresh)
    if ((-not $Refresh) -and $script:Cache.ContainsKey('DriverStoreAnalysis')) { return $script:Cache['DriverStoreAnalysis'] }
    $ds = Get-DMDriverStorePackages -Refresh:$Refresh
    $inUse = New-DMMap
    foreach ($v in (Get-DMSignedDriverMap -Refresh:$Refresh).Values) { if ($v.InfName) { $inUse[[string]$v.InfName] = $true } }
    $rows = New-Object System.Collections.ArrayList
    foreach ($p in @($ds.Packages)) {
        $used = $inUse.ContainsKey($p.PublishedName)
        $protect = ''
        if (Test-DMMatch $p.Provider 'Microsoft') { $protect = 'Microsoft sağlayıcı' }
        elseif ($script:ProtectedClassGuids -contains $p.ClassGuid) { $protect = 'Kritik sınıf (chipset/storage/network/USB/input)' }
        [void]$rows.Add([pscustomobject]@{ PublishedName = $p.PublishedName; OriginalName = $p.OriginalName; Provider = $p.Provider; ClassName = $p.ClassName; ClassGuid = $p.ClassGuid; DriverDate = $p.DriverDate; DriverVersion = $p.DriverVersion; Signer = $p.Signer; InUse = $used; Protected = $protect })
    }
    $groups = @($rows | Group-Object -Property { (ConvertTo-DMUpper $_.OriginalName) + '|' + (ConvertTo-DMUpper $_.Provider) } | Where-Object { $_.Count -gt 1 })
    $dups = New-Object System.Collections.ArrayList
    $cands = New-Object System.Collections.ArrayList
    foreach ($g in $groups) {
        $members = @($g.Group)
        [void]$dups.Add([pscustomobject]@{ OriginalName = $members[0].OriginalName; Provider = $members[0].Provider; Count = $members.Count; Packages = (($members | ForEach-Object { $_.PublishedName + ' v' + $_.DriverVersion + $(if ($_.InUse) { ' [kullanımda]' } else { '' }) }) -join ', ') })
        $usedMembers = @($members | Where-Object { $_.InUse })
        if ($usedMembers.Count -eq 0) { continue }
        foreach ($m in $members) {
            if ($m.InUse -or $m.Protected) { continue }
            $olderThanAllUsed = $true
            foreach ($um in $usedMembers) {
                $c = Compare-DMVersion $m.DriverVersion $um.DriverVersion
                if ($null -eq $c -or $c -ge 0) { $olderThanAllUsed = $false; break }
            }
            if ($olderThanAllUsed) {
                [void]$cands.Add([pscustomobject]@{ PublishedName = $m.PublishedName; OriginalName = $m.OriginalName; Provider = $m.Provider; DriverVersion = $m.DriverVersion; DriverDate = $m.DriverDate; InUseVersion = (($usedMembers | ForEach-Object { $_.DriverVersion }) -join ', ') })
            }
        }
    }
    $analysis = [pscustomobject]@{
        Success         = $ds.Success
        ErrorText       = $ds.ErrorText
        Total           = $rows.Count
        InUseCount      = @($rows | Where-Object { $_.InUse }).Count
        NotInUseCount   = @($rows | Where-Object { -not $_.InUse }).Count
        DuplicateGroups = $dups.ToArray()
        Candidates      = $cands.ToArray()
        Packages        = $rows.ToArray()
    }
    $script:Cache['DriverStoreAnalysis'] = $analysis
    Write-DMLog -Level Info -Action 'DriverStore' -Result ('{0} paket, {1} kullanımda, {2} temizlik adayı' -f $analysis.Total, $analysis.InUseCount, $cands.Count) -Quiet
    return $analysis
}

function Show-DMDriverStore {
    param($Analysis)
    Write-DMSection 'DRIVERSTORE ANALİZİ (salt okunur)'
    if (-not $Analysis.Success) { Write-DMOut ('  ' + $Analysis.ErrorText) 'Warn'; return }
    Write-DMOut ('  Toplam OEM paket: {0} | Kullanımda: {1} | Kullanılmayan: {2}' -f $Analysis.Total, $Analysis.InUseCount, $Analysis.NotInUseCount) 'Head'
    Write-DMOut '  Kural: kullanılan, Microsoft, kritik (chipset/storage/network/USB) sürücüler asla silinmez; otomatik silme yoktur.' 'Dim'
    Write-DMOut ''
    Write-DMOut '  Aynı paketin birden fazla sürümü:' 'Info'
    Write-DMTable -Rows @($Analysis.DuplicateGroups) -Property OriginalName, Provider, Count, Packages
    Write-DMOut ''
    Write-DMOut '  Temizlik adayları (kullanılmayan, kullanımdaki sürümden eski OEM kopyaları):' 'Info'
    Write-DMTable -Rows @($Analysis.Candidates) -Property PublishedName, OriginalName, Provider, DriverVersion, InUseVersion
}

function Invoke-DMDriverStoreCleanup {
    # Tamamen opsiyonel modül. DryRun'da yalnızca raporlar; yalnızca etkileşimli yazılı onayla çalışır.
    param($Analysis)
    $cands = @($Analysis.Candidates)
    if ($cands.Count -eq 0) { Write-DMOut '  Temizlenecek güvenli aday yok.' 'Good'; return }
    if ($script:Opt.DryRun) { Write-DMOut ('  DryRun: {0} aday listelendi, hiçbiri silinmeyecek.' -f $cands.Count) 'Info'; return }
    if (-not $script:Opt.IsAdmin) { Write-DMOut ('  DriverStore temizliği için ' + $script:MsgAdmin) 'Bad'; return }
    if ($script:Opt.Unattended -or -not $script:Opt.Interactive) { Write-DMOut '  DriverStore temizliği yalnızca etkileşimli onayla yapılır; atlandı.' 'Warn'; return }
    if (-not (Read-DMTypedConfirm -Prompt ('  {0} kullanılmayan eski OEM sürücü paketi DriverStore''dan kaldırılsın mı?' -f $cands.Count))) {
        Write-DMOut '  Temizlik iptal edildi.' 'Dim'
        return
    }
    $pnp = Get-DMPnpUtilPath
    # Geri alma: her paket silinmeden önce dışa aktarılır; yedeği alınamayan paket silinmez.
    $backupRoot = Join-Path $script:BaseDir ('DriverStoreBackup\' + $script:RunStamp)
    $backedUp = 0
    foreach ($c in $cands) {
        try {
            $backupDir = Join-Path $backupRoot $c.PublishedName
            $null = New-Item -ItemType Directory -Path $backupDir -Force -ErrorAction Stop
            $expOut = (& $pnp '/export-driver' $c.PublishedName $backupDir 2>&1 | Out-String)
            $expCode = $LASTEXITCODE
            if ($expCode -ne 0 -or -not (Get-ChildItem -LiteralPath $backupDir -Filter '*.inf' -ErrorAction SilentlyContinue)) {
                Write-DMLog -Level Warning -Action 'DriverStoreCleanup' -Driver $c.PublishedName -Version $c.DriverVersion -Source 'pnputil' -Result ('Yedeklenemedi (ExitCode {0}); silinmedi' -f $expCode) -ErrorText (Limit-DMText $expOut.Trim() 200)
                continue
            }
            $backedUp++
            # /force ve /uninstall KULLANILMAZ: kullanımdaki paketleri pnputil zaten reddeder.
            $out = (& $pnp '/delete-driver' $c.PublishedName 2>&1 | Out-String)
            $code = $LASTEXITCODE
            if ($code -eq 0) {
                Write-DMLog -Level Info -Action 'DriverStoreCleanup' -Driver $c.PublishedName -Version $c.DriverVersion -Source 'pnputil' -Result 'Silme komutu başarılı' -Quiet
            } else {
                Write-DMLog -Level Warning -Action 'DriverStoreCleanup' -Driver $c.PublishedName -Version $c.DriverVersion -Source 'pnputil' -Result ('ExitCode ' + $code) -ErrorText (Limit-DMText $out.Trim() 200)
            }
        } catch {
            Write-DMLog -Level Error -Action 'DriverStoreCleanup' -Driver $c.PublishedName -Result 'Silinemedi' -ErrorText $_.Exception.Message
        }
    }
    # Doğrulama: DriverStore yeniden listelenir
    $after = Get-DMDriverStorePackages -Refresh
    $names = New-DMMap
    foreach ($p in @($after.Packages)) { $names[$p.PublishedName] = $true }
    foreach ($c in $cands) {
        if ($after.Success -and -not $names.ContainsKey($c.PublishedName)) { Write-DMOut ('  Kaldırıldı (doğrulandı): ' + $c.PublishedName + ' v' + $c.DriverVersion) 'Good' }
        else { Write-DMOut ('  Kaldırılmadı / doğrulanamadı: ' + $c.PublishedName) 'Warn' }
    }
    if ($backedUp -gt 0) {
        Write-DMOut ('  Yedek: ' + $backupRoot) 'Info'
        Write-DMOut ('  Geri yüklemek için: pnputil /add-driver "' + $backupRoot + '\*.inf" /subdirs /install') 'Dim'
    }
    $script:Cache.Remove('DriverStoreAnalysis')
}

#endregion

#region Ekran çıktıları

function Show-DMSystemInfo {
    $si = Get-DMSystemInfo
    $net = Test-DMInternet
    Write-DMSection 'SİSTEM BİLGİSİ'
    Write-DMOut ('  Windows      : {0} ({1}) {2} Build {3}.{4} {5}' -f $si.OSName, $si.OSFamily, $si.DisplayVersion, $si.Build, $si.UBR, $si.Architecture)
    Write-DMOut ('  PowerShell   : {0} ({1})' -f $si.PSVersion, $si.PSEdition)
    $adm = 'Hayır (bazı sorgular sınırlı)'
    if ($si.IsAdmin) { $adm = 'Evet' }
    Write-DMOut ('  Yönetici     : ' + $adm)
    Write-DMOut ('  CPU          : {0} ({1} çekirdek / {2} iş parçacığı)' -f $si.CPU, $si.Cores, $si.Threads)
    Write-DMOut ('  RAM          : {0} GB' -f $si.RAMGB)
    Write-DMOut ('  Sistem       : {0} {1}' -f $si.SystemManufacturer, $si.SystemModel)
    Write-DMOut ('  Anakart      : {0} {1} {2}' -f $si.BoardManufacturer, $si.BoardProduct, $si.BoardVersion)
    Write-DMOut ('  BIOS         : {0} {1} ({2})' -f $si.BIOSManufacturer, $si.BIOSVersion, $si.BIOSDate)
    foreach ($d in @($si.Disks)) { Write-DMOut ('  Disk         : ' + $d) }
    if ($net.Online) { Write-DMOut ('  İnternet     : Var (' + $net.Method + ')') 'Good' } else { Write-DMOut ('  İnternet     : Yok - ' + $net.Detail) 'Warn' }
    Write-DMOut '  Not: İşlemci için ayrı üretici sürücüsü gerekmez; chipset ihtiyacı anakart/platform (PCH) cihazları üzerinden değerlendirilir.' 'Dim'
    if ($si.OSFamily -ceq 'Desteklenmeyen Windows sürümü') { Write-DMOut '  Bu araç Windows 10/11 için tasarlanmıştır.' 'Warn' }
}

function Show-DMBoardSupport {
    $b = Get-DMBoardSupport
    Write-DMSection 'ANAKART / SİSTEM ÜRETİCİSİ'
    Write-DMOut ('  Anakart : ' + $b.Board)
    Write-DMOut ('  Model   : ' + $b.Model)
    if ($b.Url) { Write-DMOut ('  Resmi destek sayfası (' + $b.Vendor + '): ' + $b.Url) 'Info' }
    Write-DMOut ('  ' + $b.Note) 'Dim'
}

function Show-DMGpuReport {
    Write-DMSection 'GPU DEĞERLENDİRMESİ'
    $g = @(Get-DMGpuReport)
    if ($g.Count -eq 0) { Write-DMOut '  Ekran bağdaştırıcısı bulunamadı.' 'Warn'; return }
    foreach ($x in $g) {
        $style = 'Good'
        if ($x.IsBasicDisplay -or $x.ProblemCode -ne 0) { $style = 'Warn' }
        Write-DMOut ('  {0} [{1}]' -f $x.Name, $x.Vendor) 'Head'
        Write-DMOut ('    Durum   : ' + $x.State) $style
        $vv = ''
        if ($x.VendorVersion) { $vv = ' (NVIDIA ' + $x.VendorVersion + ')' }
        Write-DMOut ('    Sürücü  : {0} {1}{2} {3}' -f $x.DriverProvider, $x.DriverVersion, $vv, $x.DriverDate)
        if ($x.OfficialUrl) { Write-DMOut ('    Resmi   : ' + $x.OfficialUrl) 'Info' }
        foreach ($n in @($x.Notes)) { Write-DMOut ('    Not     : ' + $n) 'Dim' }
    }
}

function Show-DMIntelReport {
    $r = @(Get-DMIntelPlatformReport)
    if ($r.Count -eq 0) { return }
    Write-DMSection 'INTEL PLATFORM BİLEŞENLERİ (ayrı ayrı)'
    Write-DMTable -Rows $r -Property Area, Devices, Problems, Providers, Versions, Assessment
}

function Show-DMInventory {
    $inv = @(Get-DMTargetInventory)
    Write-DMSection 'DONANIM ENVANTERİ (kategori bazında)'
    $groups = @($inv | Group-Object -Property Category | Sort-Object -Property Name)
    $rows = @($groups | ForEach-Object {
            [pscustomobject]@{ Category = $_.Name; Total = $_.Count; Problems = @($_.Group | Where-Object { $_.IsProblem -or $_.IsMissingDriver }).Count }
        })
    Write-DMTable -Rows $rows -Property Category, Total, Problems
    Write-DMOut ''
    Write-DMOut '  Fiziksel cihazlar ve mevcut sürücüler:' 'Info'
    $phys = @($inv | Where-Object { -not $_.IsVirtual } | Select-Object Category,
        @{ Name = 'Name'; Expression = { Limit-DMText $_.Name 55 } },
        @{ Name = 'State'; Expression = { Limit-DMText $_.ProblemText 32 } },
        @{ Name = 'Provider'; Expression = { Limit-DMText $_.DriverProvider 24 } }, DriverVersion, DriverDate)
    Write-DMTable -Rows $phys -Property Category, Name, State, Provider, DriverVersion, DriverDate
    $virt = @($inv | Where-Object { $_.IsVirtual }).Count
    Write-DMOut ('  (+{0} sanal/yazılım cihazı listelenmedi; ayrıntı için -Verbose veya JSON raporu)' -f $virt) 'Dim'
    if ($VerbosePreference -ne 'SilentlyContinue') {
        Write-DMTable -Rows @($inv | Where-Object { $_.IsVirtual }) -Property Category, Name, ProblemText, DriverProvider, DriverVersion
    }
}

function Show-DMProblemDevices {
    $inv = @(Get-DMTargetInventory)
    $probs = @($inv | Where-Object { $_.IsProblem -or $_.IsMissingDriver })
    Write-DMSection 'EKSİK / PROBLEMLİ CİHAZLAR'
    $unknown = @($probs | Where-Object { $_.Category -ceq 'Unknown' })
    if ($probs.Count -eq 0) { Write-DMOut '  Problemli veya sürücüsü eksik cihaz yok.' 'Good'; return }
    if ($unknown.Count -gt 0) { Write-DMOut ('  Bilinmeyen cihaz (Unknown Device): {0}' -f $unknown.Count) 'Bad' }
    $rows = @($probs | Select-Object Status, Class, Category,
        @{ Name = 'FriendlyName'; Expression = { Limit-DMText $_.Name 45 } },
        @{ Name = 'Problem'; Expression = { $_.ProblemText } }, Manufacturer, InstanceId)
    Write-DMTable -Rows $rows -Property Status, Class, Category, FriendlyName, Problem, Manufacturer, InstanceId
    foreach ($u in $unknown) {
        $hint = $u.HintCategory
        if (-not $hint) { $hint = 'belirlenemedi' }
        $firstId = ''
        foreach ($id in @($u.HardwareIds)) { $firstId = $id; break }
        Write-DMOut ('  Unknown: {0} | Olası tür: {1} | Üretici: {2} {3} | HWID: {4}' -f $u.Name, $hint, $u.Vendor, $u.VendorId, $firstId) 'Warn'
        $cu = Get-DMCatalogUrl -HardwareIds $u.HardwareIds
        if ($cu) { Write-DMOut ('           Microsoft Update Catalog: ' + $cu) 'Dim' }
    }
    # Eşleşme bulunamayan cihazın tam kimliği: Microsoft Update Catalog'da veya üretici sayfasında
    # doğru paketi aramak için gereken bilgi budur.
    Write-DMOut '  Donanım kimlikleri (HardwareID / CompatibleID):' 'Info'
    foreach ($p in $probs) {
        Write-DMOut ('  - {0}' -f $p.Name) 'Warn'
        $hwIds = @($p.HardwareIds | Where-Object { $_ })
        $compatIds = @($p.CompatibleIds | Where-Object { $_ })
        if ($hwIds.Count -eq 0 -and $compatIds.Count -eq 0) { Write-DMOut '      (kimlik okunamadı)' 'Dim'; continue }
        foreach ($id in $hwIds) { Write-DMOut ('      HardwareID   : ' + $id) 'Dim' }
        foreach ($id in $compatIds) { Write-DMOut ('      CompatibleID : ' + $id) 'Dim' }
    }
    foreach ($p in $probs) {
        Write-DMLog -Level Info -Action 'Problem' -DeviceName $p.Name -Driver $p.InfName -Version $p.DriverVersion -Result $p.ProblemText -ErrorText $p.InstanceId -Quiet
    }
}

function Show-DMWindowsUpdateResults {
    param($Search)
    Write-DMSection 'WINDOWS UPDATE SÜRÜCÜLERİ'
    if (-not $Search.Success) { Write-DMOut ('  ' + $Search.Reason) 'Warn'; return }
    Write-DMOut ('  ' + $Search.Reason) 'Head'
    $rows = @(@($Search.Updates) | Select-Object @{ Name = 'Title'; Expression = { Limit-DMText $_.Title 60 } }, DriverDate, SizeMB, Relevance,
        @{ Name = 'Devices'; Expression = { Limit-DMText ((@($_.MatchedDevices)) -join ', ') 50 } })
    Write-DMTable -Rows $rows -Property Title, DriverDate, SizeMB, Relevance, Devices
    Write-DMOut '  Relevance: Missing/Problem = eksik/problemli cihaz, Update = daha yeni tarihli, NotNewer = kurulu sürücü güncel, NoDevice = bağlı cihaz yok.' 'Dim'
}

function Show-DMOfflineRepository {
    $repo = Get-DMOfflineRepository
    Write-DMSection 'YEREL SÜRÜCÜ DEPOSU'
    if (-not $repo.Exists) {
        Write-DMOut ('  Klasör yok: ' + $repo.Path) 'Dim'
        Write-DMOut '  Opsiyonel: Drivers\Intel, Drivers\NVIDIA, Drivers\Realtek, Drivers\AMD, Drivers\Other altına .inf tabanlı (imzalı) paketler koyabilirsiniz.' 'Dim'
        return
    }
    Write-DMOut ('  {0} -> {1} INF paketi' -f $repo.Path, $repo.InfCount) 'Head'
    $m = @(Find-DMOfflineMatches -Devices @(Get-DMTargetInventory))
    $script:Cache['OfflineMatches'] = $m
    $rows = @($m | Select-Object @{ Name = 'Device'; Expression = { Limit-DMText $_.Device 40 } }, InfName, InfVersion, InstalledVersion, MatchType, Comparison, NeedsInstall)
    Write-DMTable -Rows $rows -Property Device, InfName, InfVersion, InstalledVersion, MatchType, Comparison, NeedsInstall
}

#endregion

#region Rapor ve özet

function Get-DMSummaryData {
    $inv = @(Get-DMTargetInventory)
    $pr = Test-DMPendingReboot
    return [pscustomobject]@{
        Devices        = $inv.Count
        Working        = @($inv | Where-Object { $_.ProblemCode -eq 0 -and -not $_.IsProblem }).Count
        Problems       = @($inv | Where-Object { $_.IsProblem }).Count
        Missing        = @($inv | Where-Object { $_.IsMissingDriver }).Count
        Installed      = $script:Stats.Installed
        Updated        = $script:Stats.Updated
        Skipped        = $script:Stats.Skipped
        Failed         = $script:Stats.Failed
        PendingVerify  = $script:Stats.PendingVerify
        RebootRequired = [bool]$pr.Pending
    }
}

function Show-DMSummary {
    $s = Get-DMSummaryData
    $rb = 'NO'
    if ($s.RebootRequired) { $rb = 'YES' }
    Write-Host ''
    Write-Host '==============================' -ForegroundColor Cyan
    Write-Host 'DRIVER INSTALLATION SUMMARY' -ForegroundColor Cyan
    Write-Host ('Devices : ' + $s.Devices)
    Write-Host ('Working : ' + $s.Working)
    Write-Host ('Problems : ' + $s.Problems)
    Write-Host ('Missing : ' + $s.Missing)
    Write-Host ('Installed : ' + $s.Installed)
    Write-Host ('Updated : ' + $s.Updated)
    Write-Host ('Skipped : ' + $s.Skipped)
    Write-Host ('Failed : ' + $s.Failed)
    if ($s.PendingVerify -gt 0) { Write-Host ('Pending Verify : ' + $s.PendingVerify) -ForegroundColor Yellow }
    $rbColor = 'Green'
    if ($s.RebootRequired) { $rbColor = 'Yellow' }
    Write-Host ('Reboot Required : ' + $rb) -ForegroundColor $rbColor
    Write-Host '==============================' -ForegroundColor Cyan
    if ($script:Opt.DryRun) {
        $planned = @($script:LastPlan | Where-Object { $_.Action -ceq 'Install' -or $_.Action -ceq 'Update' }).Count
        Write-Host ('DryRun: hiçbir değişiklik yapılmadı. Planlanan otomatik işlem: {0}' -f $planned) -ForegroundColor DarkGray
    }
    if ($script:LogFile) { Write-Host ('Log: ' + $script:LogFile) -ForegroundColor DarkGray }
    Write-DMLog -Level Info -Action 'Summary' -Result ('Devices={0} Working={1} Problems={2} Missing={3} Installed={4} Updated={5} Skipped={6} Failed={7} Reboot={8}' -f $s.Devices, $s.Working, $s.Problems, $s.Missing, $s.Installed, $s.Updated, $s.Skipped, $s.Failed, $rb) -Quiet
}

function New-DMReportData {
    $si = Get-DMSystemInfo
    $inv = @(Get-DMTargetInventory)
    $wu = $null
    if ($script:Cache.ContainsKey('WUSearch')) { $wu = $script:Cache['WUSearch'] }
    $repo = $null
    if ($script:Cache.ContainsKey('OfflineRepo')) { $repo = $script:Cache['OfflineRepo'] }
    $ds = $null
    if ($script:Cache.ContainsKey('DriverStoreAnalysis')) { $ds = $script:Cache['DriverStoreAnalysis'] }
    $offMatches = @()
    if ($script:Cache.ContainsKey('OfflineMatches')) { $offMatches = @($script:Cache['OfflineMatches']) }
    $rp = $null
    if ($script:Cache.ContainsKey('RestorePointInfo')) { $rp = $script:Cache['RestorePointInfo'] }
    elseif ($script:Cache.ContainsKey('RestorePointStatus')) { $rp = $script:Cache['RestorePointStatus'] }
    $wuBlock = [pscustomobject]@{ Performed = $false; Success = $false; Reason = 'Kontrol edilmedi'; Updates = @() }
    if ($null -ne $wu) { $wuBlock = [pscustomobject]@{ Performed = $wu.Performed; Success = $wu.Success; Reason = $wu.Reason; Updates = @($wu.Updates) } }
    $repoBlock = [pscustomobject]@{ Path = [string]$script:Opt.DriversPath; Exists = $false; InfCount = 0; Packages = @() }
    if ($null -ne $repo) {
        $repoBlock = [pscustomobject]@{ Path = $repo.Path; Exists = $repo.Exists; InfCount = $repo.InfCount; Packages = @($repo.Packages | Select-Object InfName, Provider, Class, DriverVersion, DriverDate, HardwareIdCount, CatalogFile, InfPath) }
    }
    $dsBlock = $null
    if ($null -ne $ds) { $dsBlock = [pscustomobject]@{ Success = $ds.Success; ErrorText = $ds.ErrorText; Total = $ds.Total; InUseCount = $ds.InUseCount; NotInUseCount = $ds.NotInUseCount; DuplicateGroups = @($ds.DuplicateGroups); Candidates = @($ds.Candidates) } }
    $internet = $null
    if ($script:Cache.ContainsKey('Internet')) { $internet = $script:Cache['Internet'] }
    return [pscustomobject]@{
        Tool              = $script:ToolName
        ToolVersion       = $script:ToolVersion
        Generated         = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', $script:Inv)
        Mode              = $script:Opt.Mode
        DryRun            = [bool]$script:Opt.DryRun
        Filters           = [pscustomobject]@{ Device = [string]$script:Opt.DeviceFilter; Category = (@($script:Opt.CategoryFilter) -join ',') }
        System            = $si
        Internet          = $internet
        Summary           = (Get-DMSummaryData)
        ProblemDevices    = @($inv | Where-Object { $_.IsProblem -or $_.IsMissingDriver } | Select-Object Status, Class, Category, HintCategory, Name, ProblemCode, ProblemText, Manufacturer, Vendor, InstanceId, HardwareIds)
        GPU               = @(Get-DMGpuReport)
        IntelPlatform     = @(Get-DMIntelPlatformReport)
        BoardSupport      = (Get-DMBoardSupport)
        WindowsUpdate     = $wuBlock
        OfflineRepository = $repoBlock
        OfflineMatches    = $offMatches
        Plan              = @($script:LastPlan)
        Results           = @($script:Results.ToArray())
        RestorePoint      = $rp
        DriverStore       = $dsBlock
        Devices           = @($inv | Select-Object Category, HintCategory, Name, Class, Status, ProblemCode, ProblemText, Vendor, VendorId, Manufacturer, DriverProvider, DriverVersion, DriverDate, InfName, DriverSigned, IsVirtual, IsBasicDisplay, InstanceId, HardwareIds, CompatibleIds)
    }
}

function Initialize-DMReportDir {
    if (-not (Test-Path -LiteralPath $script:ReportDir -PathType Container)) { $null = New-Item -ItemType Directory -Path $script:ReportDir -Force -ErrorAction Stop }
}

function Export-DMJsonReport {
    param($Data)
    try {
        Initialize-DMReportDir
        $path = Join-Path $script:ReportDir ('DriverReport-' + $script:RunStamp + '.json')
        $json = $Data | ConvertTo-Json -Depth 6
        [System.IO.File]::WriteAllText($path, $json, $script:Utf8NoBom)
        Write-DMOut ('JSON raporu: ' + $path) 'Good'
        Write-DMLog -Level Info -Action 'Report' -Source $path -Result 'JSON raporu yazıldı' -Quiet
        return $path
    } catch {
        Write-DMLog -Level Error -Action 'Report' -Result 'JSON raporu yazılamadı' -ErrorText $_.Exception.Message
        return $null
    }
}

function ConvertTo-DMHtmlTable {
    param([object[]]$Rows, [string[]]$Columns)
    if ($null -eq $Rows -or $Rows.Count -eq 0) { return '<p class="muted">Kayıt yok.</p>' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<div class="scroll"><table><thead><tr>')
    foreach ($c in $Columns) { [void]$sb.Append('<th>' + (ConvertTo-DMHtml $c) + '</th>') }
    [void]$sb.Append('</tr></thead><tbody>')
    foreach ($r in $Rows) {
        [void]$sb.Append('<tr>')
        foreach ($c in $Columns) {
            $v = $null
            $prop = $r.PSObject.Properties[$c]
            if ($null -ne $prop) { $v = $prop.Value }
            [void]$sb.Append('<td>' + (ConvertTo-DMHtml $v) + '</td>')
        }
        [void]$sb.Append('</tr>')
    }
    [void]$sb.Append('</tbody></table></div>')
    return $sb.ToString()
}

function Export-DMHtmlReport {
    param($Data)
    try {
        Initialize-DMReportDir
        $path = Join-Path $script:ReportDir ('DriverReport-' + $script:RunStamp + '.html')
        $s = $Data.Summary
        $si = $Data.System
        $rb = 'NO'
        if ($s.RebootRequired) { $rb = 'YES' }
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.AppendLine('<!DOCTYPE html><html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
        [void]$sb.AppendLine('<title>Driver Report</title><style>')
        [void]$sb.AppendLine(':root{--bg:#f6f7f9;--fg:#1d2330;--card:#ffffff;--line:#d9dde5;--muted:#667085;--accent:#1f6feb;--bad:#c62828;--ok:#2e7d32}')
        [void]$sb.AppendLine('@media (prefers-color-scheme: dark){:root{--bg:#12151b;--fg:#e6e9ef;--card:#1b2029;--line:#2e3542;--muted:#98a2b3;--accent:#58a6ff;--bad:#ff6b6b;--ok:#6fcf73}}')
        [void]$sb.AppendLine('body{margin:0;padding:16px;background:var(--bg);color:var(--fg);font-family:Segoe UI,system-ui,sans-serif;font-size:14px}h1{font-size:22px}h2{font-size:17px;margin-top:28px;border-bottom:1px solid var(--line);padding-bottom:4px}')
        [void]$sb.AppendLine('.scroll{overflow-x:auto}table{border-collapse:collapse;width:100%;background:var(--card)}th,td{border:1px solid var(--line);padding:4px 6px;text-align:left;vertical-align:top}th{background:var(--line)}.muted{color:var(--muted)}')
        [void]$sb.AppendLine('.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px}.tile{background:var(--card);border:1px solid var(--line);padding:8px;border-radius:6px}.tile b{display:block;font-size:20px}')
        [void]$sb.AppendLine('</style></head><body>')
        [void]$sb.AppendLine('<h1>' + (ConvertTo-DMHtml ($Data.Tool + ' - Sürücü Raporu')) + '</h1>')
        [void]$sb.AppendLine('<p class="muted">' + (ConvertTo-DMHtml ('Oluşturma: ' + $Data.Generated + ' | Mod: ' + $Data.Mode + ' | DryRun: ' + $Data.DryRun + ' | Bilgisayar: ' + $si.ComputerName)) + '</p>')
        [void]$sb.AppendLine('<h2>Özet</h2><div class="grid">')
        foreach ($pair in @(@('Devices', $s.Devices), @('Working', $s.Working), @('Problems', $s.Problems), @('Missing', $s.Missing), @('Installed', $s.Installed), @('Updated', $s.Updated), @('Skipped', $s.Skipped), @('Failed', $s.Failed), @('Reboot Required', $rb))) {
            [void]$sb.AppendLine('<div class="tile">' + (ConvertTo-DMHtml $pair[0]) + '<b>' + (ConvertTo-DMHtml $pair[1]) + '</b></div>')
        }
        [void]$sb.AppendLine('</div>')
        [void]$sb.AppendLine('<h2>Sistem</h2>')
        $sysRows = @(
            [pscustomobject]@{ Key = 'Windows'; Value = ('{0} ({1}) {2} Build {3}.{4} {5}' -f $si.OSName, $si.OSFamily, $si.DisplayVersion, $si.Build, $si.UBR, $si.Architecture) },
            [pscustomobject]@{ Key = 'PowerShell'; Value = ($si.PSVersion + ' ' + $si.PSEdition) },
            [pscustomobject]@{ Key = 'Yönetici'; Value = $si.IsAdmin },
            [pscustomobject]@{ Key = 'CPU'; Value = $si.CPU },
            [pscustomobject]@{ Key = 'RAM (GB)'; Value = $si.RAMGB },
            [pscustomobject]@{ Key = 'Sistem'; Value = ($si.SystemManufacturer + ' ' + $si.SystemModel) },
            [pscustomobject]@{ Key = 'Anakart'; Value = ($si.BoardManufacturer + ' ' + $si.BoardProduct + ' ' + $si.BoardVersion) },
            [pscustomobject]@{ Key = 'BIOS'; Value = ($si.BIOSManufacturer + ' ' + $si.BIOSVersion + ' ' + $si.BIOSDate) },
            [pscustomobject]@{ Key = 'Diskler'; Value = (@($si.Disks) -join ' | ') },
            [pscustomobject]@{ Key = 'Anakart destek sayfası'; Value = $Data.BoardSupport.Url }
        )
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows $sysRows -Columns @('Key', 'Value')))
        [void]$sb.AppendLine('<h2>Eksik / Problemli Cihazlar</h2>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.ProblemDevices) -Columns @('Status', 'Class', 'Category', 'HintCategory', 'Name', 'ProblemText', 'Manufacturer', 'Vendor', 'InstanceId')))
        [void]$sb.AppendLine('<h2>GPU</h2>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.GPU) -Columns @('Name', 'Vendor', 'State', 'DriverProvider', 'DriverVersion', 'VendorVersion', 'DriverDate', 'OfficialUrl', 'Notes')))
        [void]$sb.AppendLine('<h2>Intel Platform</h2>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.IntelPlatform) -Columns @('Area', 'Devices', 'Problems', 'Providers', 'Versions', 'Assessment')))
        [void]$sb.AppendLine('<h2>Windows Update</h2><p>' + (ConvertTo-DMHtml $Data.WindowsUpdate.Reason) + '</p>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.WindowsUpdate.Updates) -Columns @('Title', 'DriverDate', 'SizeMB', 'Relevance', 'MatchedDevices', 'HardwareId')))
        [void]$sb.AppendLine('<h2>Yerel Sürücü Deposu</h2><p>' + (ConvertTo-DMHtml ($Data.OfflineRepository.Path + ' (INF: ' + $Data.OfflineRepository.InfCount + ')')) + '</p>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.OfflineMatches) -Columns @('Device', 'InfName', 'InfVersion', 'InstalledVersion', 'MatchType', 'Comparison', 'NeedsInstall', 'Reason')))
        [void]$sb.AppendLine('<h2>Plan</h2>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.Plan) -Columns @('No', 'Priority', 'Category', 'Device', 'Action', 'Source', 'Driver', 'Version', 'Signature', 'Reason')))
        [void]$sb.AppendLine('<h2>Kurulum Sonuçları</h2>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.Results) -Columns @('Time', 'Device', 'Action', 'Source', 'Driver', 'Version', 'Outcome', 'Verified', 'RebootRequired', 'Code', 'Message')))
        if ($null -ne $Data.DriverStore) {
            [void]$sb.AppendLine('<h2>DriverStore</h2><p>' + (ConvertTo-DMHtml ('Toplam: ' + $Data.DriverStore.Total + ' | Kullanımda: ' + $Data.DriverStore.InUseCount + ' | Kullanılmayan: ' + $Data.DriverStore.NotInUseCount + ' ' + $Data.DriverStore.ErrorText)) + '</p>')
            [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.DriverStore.Candidates) -Columns @('PublishedName', 'OriginalName', 'Provider', 'DriverVersion', 'InUseVersion')))
        }
        [void]$sb.AppendLine('<h2>Tüm Cihazlar</h2>')
        [void]$sb.AppendLine((ConvertTo-DMHtmlTable -Rows @($Data.Devices) -Columns @('Category', 'Name', 'Class', 'Status', 'ProblemText', 'Vendor', 'DriverProvider', 'DriverVersion', 'DriverDate', 'InfName', 'InstanceId')))
        [void]$sb.AppendLine('</body></html>')
        [System.IO.File]::WriteAllText($path, $sb.ToString(), $script:Utf8NoBom)
        Write-DMOut ('HTML raporu: ' + $path) 'Good'
        Write-DMLog -Level Info -Action 'Report' -Source $path -Result 'HTML raporu yazıldı' -Quiet
        return $path
    } catch {
        Write-DMLog -Level Error -Action 'Report' -Result 'HTML raporu yazılamadı' -ErrorText $_.Exception.Message
        return $null
    }
}

function Export-DMReports {
    param([bool]$Json, [bool]$Html)
    if (-not ($Json -or $Html)) { return }
    $data = New-DMReportData
    if ($Json) { $null = Export-DMJsonReport -Data $data }
    if ($Html) { $null = Export-DMHtmlReport -Data $data }
}

#endregion

#region Modlar

function Invoke-DMHardwareScan {
    Show-DMSystemInfo
    Show-DMBoardSupport
    Show-DMGpuReport
    Show-DMIntelReport
    Show-DMInventory
}

function Invoke-DMProblemScan {
    Show-DMProblemDevices
    Show-DMOfflineRepository
}

function Invoke-DMWindowsUpdateCheck {
    $wu = Search-DMWindowsUpdateDrivers
    Show-DMWindowsUpdateResults -Search $wu
}

function Invoke-DMModeScan {
    # Salt okunur: hiçbir değişiklik yapmaz.
    Invoke-DMHardwareScan
    Invoke-DMProblemScan
    Invoke-DMWindowsUpdateCheck
}

function Invoke-DMModeDryRun {
    param([string]$PlanMode = 'Repair')
    $script:Opt.DryRun = $true
    Write-DMOut ''
    Write-DMOut ('DRY RUN (' + $PlanMode + '): Hiçbir değişiklik yapılmayacak (kurulum, restore point, silme, state yazımı yok).') 'Info'
    Invoke-DMModeScan
    $plan = @(New-DMInstallPlan -PlanMode $PlanMode)
    Show-DMPlan -Plan $plan -Title ('DRYRUN PLANI (' + $PlanMode + ')')

    $inv = @(Get-DMTargetInventory)
    Write-DMSection 'DRYRUN CEVAPLARI'
    $probs = @($inv | Where-Object { $_.IsProblem })
    $missing = @($inv | Where-Object { $_.IsMissingDriver })
    $withDriver = @($inv | Where-Object { $_.DriverVersion -and -not $_.IsVirtual })
    Write-DMOut ('  Hangi cihazlar problemli?        : {0} -> {1}' -f $probs.Count, (Limit-DMText ((@($probs | ForEach-Object { $_.Name + ' (Code ' + $_.ProblemCode + ')' })) -join '; ') 180))
    Write-DMOut ('  Hangi driver mevcut?             : {0} fiziksel cihazda sürücü kurulu (liste: envanter tablosu)' -f $withDriver.Count)
    Write-DMOut ('  Hangi driver eksik?              : {0} -> {1}' -f $missing.Count, (Limit-DMText ((@($missing | ForEach-Object { $_.Name })) -join '; ') 180))
    $upd = New-Object System.Collections.Generic.List[string]
    if ($script:Cache.ContainsKey('WUSearch')) { foreach ($u in @($script:Cache['WUSearch'].Updates | Where-Object { $_.Relevance -ceq 'Update' })) { $upd.Add('WU: ' + $u.Title) } }
    foreach ($m in @($script:Cache['OfflineMatches'] | Where-Object { $null -ne $_ -and $_.Comparison -ceq 'Newer' -and $_.DeviceSpecific })) { $upd.Add('Yerel: ' + $m.InfName + ' ' + $m.InfVersion + ' -> ' + $m.Device) }
    Write-DMOut ('  Hangi driver güncellenebilir?    : {0} -> {1}' -f $upd.Count, (Limit-DMText ($upd -join '; ') 180))
    $srcGroups = @($plan | Group-Object -Property Source | ForEach-Object { $_.Name + '=' + $_.Count })
    Write-DMOut ('  Hangi sürücü kaynağı kullanılacak?: ' + ($srcGroups -join ', '))
    $pr = Test-DMPendingReboot
    $expected = @($plan | Where-Object { ($_.Action -ceq 'Install' -or $_.Action -ceq 'Update') -and $_.RebootExpected }).Count
    $rbText = 'Hayır'
    if ($pr.Pending) { $rbText = 'Evet, şu anda bekleyen yeniden başlatma var (' + ($pr.Reasons -join ', ') + ')' }
    elseif ($expected -gt 0) { $rbText = ('Muhtemel: {0} güncelleme yeniden başlatma isteyebilir' -f $expected) }
    Write-DMOut ('  Yeniden başlatma gerekiyor mu?    : ' + $rbText)

    $rs = Get-DMRestorePointStatus
    $rpText = 'Kurulumda sorulur (Unattended: -CreateRestorePoint / ayar).'
    if (-not $rs.StateKnown) { $rpText = 'Sistem Geri Yükleme durumu okunamadı (yönetici gerekir); kurulum modunda kontrol edilir.' }
    elseif (-not $rs.Enabled) { $rpText = 'Sistem Geri Yükleme kapalı görünüyor; oluşturulamaz (ayar değiştirilmez).' }
    elseif ($rs.RecentOwnPoint) { $rpText = 'Son 24 saatte KaanUtil noktası var; yenisi oluşturulmaz (' + $rs.RecentOwnTime + ').' }
    elseif ($rs.Throttled) { $rpText = 'Son 24 saatte bir nokta var; Windows sınırı nedeniyle yenisi oluşturulmaz.' }
    if (-not $rs.QueryOk) { $rpText += ' (Nokta listesi okunamadı: yönetici gerekebilir.)' }
    Write-DMOut ('  Geri yükleme noktası             : ' + $rpText)

    $ds = Get-DMDriverStoreAnalysis
    Show-DMDriverStore -Analysis $ds
    if ($script:Opt.CleanDriverStore) { Invoke-DMDriverStoreCleanup -Analysis $ds }
}

function Invoke-DMInstallFlow {
    # Repair / Install / Update / Unattended ortak akışı (Windows reset sonrası 1-18. adımlar).
    param([string]$PlanMode = 'Repair')
    if ($script:Opt.DryRun) { Invoke-DMModeDryRun -PlanMode $PlanMode; return }
    if (-not $script:Opt.IsAdmin) {
        Write-DMOut $script:MsgAdmin 'Bad'
        Write-DMLog -Level Error -Action 'Install' -Result 'Yönetici yetkisi yok; kurulum yapılmadı'
        $script:ExitCode = 1
        return
    }
    Write-DMLog -Level Info -Action 'InstallFlow' -Result ('Başladı: ' + $PlanMode) -Quiet
    Show-DMSystemInfo
    $pr = Test-DMPendingReboot
    if ($pr.Pending) { Write-DMOut ('  UYARI: Sistemde bekleyen yeniden başlatma var (' + ($pr.Reasons -join ', ') + '). Kurulumlar yeniden başlatma sonrası daha güvenilir olur.') 'Warn' }

    $inv = @(Get-DMTargetInventory)
    if (($PlanMode -ceq 'Repair') -and @($inv | Where-Object { ($_.IsProblem -and -not $_.IsDisabled) -or $_.IsMissingDriver }).Count -gt 0) {
        Invoke-DMDeviceRescan
    }
    Show-DMGpuReport
    Show-DMProblemDevices
    $wu = Search-DMWindowsUpdateDrivers
    Show-DMWindowsUpdateResults -Search $wu
    $plan = @(New-DMInstallPlan -PlanMode $PlanMode)
    Show-DMPlan -Plan $plan -Title ('SÜRÜCÜ KURULUM PLANI (' + $PlanMode + ')')
    $actionable = @($plan | Where-Object { $_.Action -ceq 'Install' -or $_.Action -ceq 'Update' })
    if ($actionable.Count -eq 0) {
        Write-DMOut '  Otomatik kurulacak sürücü yok. Gereksiz kurulum, indirme veya restore point yapılmadı.' 'Good'
        Invoke-DMInstallPlan -Plan $plan
        Update-DMStateAfterInstall -RunMode $PlanMode
        return
    }
    $confirmed = $true
    if (-not $script:Opt.Unattended) {
        $confirmed = Read-DMYesNo -Prompt ('Plan onaylanıyor mu? {0} sürücü kurulacak/güncellenecek' -f $actionable.Count) -Default $false
    }
    if (-not $confirmed) {
        Write-DMOut '  Plan onaylanmadı; hiçbir değişiklik yapılmadı.' 'Warn'
        Write-DMLog -Level Info -Action 'Plan' -Result 'Kullanıcı planı onaylamadı' -Quiet
        return
    }
    if (-not (Invoke-DMRestorePointStep)) {
        Write-DMOut '  Kurulum iptal edildi (geri yükleme noktası yok ve devam onaylanmadı).' 'Warn'
        Write-DMLog -Level Warning -Action 'RestorePoint' -Result 'Kurulum kullanıcı tarafından iptal edildi'
        return
    }
    Invoke-DMInstallPlan -Plan $plan
    Update-DMStateAfterInstall -RunMode $PlanMode
    # Son doğrulama: envanter yeniden taranır
    Clear-DMDeviceCache
    $null = Get-DMInventory -Refresh
    Write-DMSection 'SON DOĞRULAMA'
    Show-DMProblemDevices
    Show-DMRebootNotice
    if ($script:Stats.Failed -gt 0) { $script:ExitCode = 2 }
}

function Invoke-DMModeVerify {
    # Reboot sonrası / kurulum sonrası doğrulama. Sistemi değiştirmez; yalnızca state dosyasını günceller.
    Write-DMSection 'SÜRÜCÜ DOĞRULAMA'
    $state = Read-DMState
    Clear-DMDeviceCache
    $null = Get-DMInventory -Refresh
    if ($null -ne $state) {
        Write-DMOut ('  Son çalıştırma: {0} ({1})' -f $state.LastRun, $state.LastMode) 'Dim'
        $lastRun = $null
        try { $lastRun = [datetime]::Parse([string]$state.LastRun, $script:Inv, [System.Globalization.DateTimeStyles]::RoundtripKind) } catch { $lastRun = $null }
        $null = Get-DMSystemInfo
        $boot = $script:Cache['LastBootValue']
        if ($state.RebootRequired -and $null -ne $lastRun -and $boot -is [datetime]) {
            if ($boot -gt $lastRun.ToLocalTime()) { Write-DMOut ('  Son çalıştırmadan sonra yeniden başlatma yapıldı (' + (Format-DMDateTime $boot) + ').') 'Good' }
            else { Write-DMOut '  Önceki kurulum yeniden başlatma bekliyor.' 'Warn' }
        }
    } else {
        Write-DMOut '  State dosyası yok; yalnızca güncel durum doğrulanıyor.' 'Dim'
    }
    $stillPending = New-Object System.Collections.ArrayList
    if ($null -ne $state -and $state.PendingVerification) {
        Write-DMOut ''
        Write-DMOut '  Bekleyen doğrulamalar:' 'Info'
        foreach ($p in @($state.PendingVerification)) {
            $ok = $true
            $texts = New-Object System.Collections.Generic.List[string]
            foreach ($iid in @($p.InstanceIds)) {
                $live = Get-DMDeviceLiveStatus -InstanceId ([string]$iid)
                $texts.Add(('Code {0} v{1}' -f $live.ProblemCode, $live.DriverVersion))
                if ($live.ProblemCode -ne 0) { $ok = $false }
            }
            if ($ok) {
                Write-DMOut ('   [OK] {0} - {1} ({2})' -f $p.Device, $p.Driver, ($texts -join '; ')) 'Good'
                Write-DMLog -Level Info -Action 'Verify' -DeviceName $p.Device -Driver $p.Driver -Version $p.Version -Source $p.Source -Result 'Doğrulandı (reboot sonrası)' -Quiet
            } else {
                Write-DMOut ('   [SORUNLU] {0} - {1} ({2})' -f $p.Device, $p.Driver, ($texts -join '; ')) 'Bad'
                Write-DMLog -Level Error -Action 'Verify' -DeviceName $p.Device -Driver $p.Driver -Version $p.Version -Source $p.Source -Result 'Doğrulanamadı' -ErrorText ($texts -join '; ')
                [void]$stillPending.Add($p)
            }
        }
    }
    if ($null -ne $state -and $state.ProblemDevices) {
        $nowMap = New-DMMap
        foreach ($d in @(Get-DMProblemSnapshot)) { $nowMap[$d.InstanceId] = $d }
        $resolved = @($state.ProblemDevices | Where-Object { -not $nowMap.ContainsKey([string]$_.InstanceId) })
        if ($resolved.Count -gt 0) {
            Write-DMOut ''
            Write-DMOut ('  Önceki çalıştırmadan bu yana çözülen cihazlar: {0}' -f $resolved.Count) 'Good'
            foreach ($r in $resolved) { Write-DMOut ('   - ' + $r.Name) 'Good' }
        }
    }
    Show-DMProblemDevices
    Show-DMRebootNotice
    if (-not $script:Opt.DryRun) {
        $history = @()
        if ($null -ne $state -and $state.History) { $history = @($state.History) }
        $newState = [pscustomobject]@{
            SchemaVersion       = 1
            Tool                = $script:ToolName
            ToolVersion         = $script:ToolVersion
            ComputerName        = [string]$env:COMPUTERNAME
            LastRun             = (Get-Date).ToString('o', $script:Inv)
            LastMode            = 'Verify'
            RebootRequired      = [bool](Test-DMPendingReboot).Pending
            PendingVerification = $stillPending.ToArray()
            ProblemDevices      = @(Get-DMProblemSnapshot)
            History             = $history
        }
        Save-DMState -State $newState
    }
}

function Invoke-DMModeReport {
    Invoke-DMModeScan
    $null = New-DMInstallPlan -PlanMode 'Repair'
    $ds = Get-DMDriverStoreAnalysis
    Show-DMDriverStore -Analysis $ds
}

function Invoke-DMResume {
    Write-DMSection 'RESUME (yeniden başlatma sonrası)'
    $state = Read-DMState
    if ($null -eq $state) {
        Write-DMOut '  State dosyası bulunamadı; normal doğrulama yapılacak.' 'Dim'
    } else {
        Write-DMOut ('  Önceki mod: {0} | Son çalıştırma: {1} | Bekleyen doğrulama: {2}' -f $state.LastMode, $state.LastRun, @($state.PendingVerification).Count) 'Info'
    }
    Invoke-DMModeVerify
}

#endregion

#region Menü

function Show-DMMainMenu {
    Write-Host ''
    Write-Host '===================================='
    Write-Host 'WINDOWS DRIVER MANAGER'
    Write-Host '[1] Donanım Tara'
    Write-Host '[2] Eksik Sürücüleri Bul'
    Write-Host '[3] Windows Update Sürücülerini Kontrol Et'
    Write-Host '[4] Sürücüleri Kur/Güncelle'
    Write-Host '[5] Sürücüleri Doğrula'
    Write-Host '[6] DriverStore Analizi'
    Write-Host '[7] Rapor Oluştur'
    Write-Host '[8] DryRun'
    Write-Host '[9] Ayarlar'
    Write-Host '[0] Çıkış'
}

function Invoke-DMMenuAction {
    param([scriptblock]$Action, [string]$Name)
    try {
        & $Action
    } catch {
        Write-DMLog -Level Error -Action ('Menu:' + $Name) -Result 'İşlem hata ile bitti' -ErrorText $_.Exception.Message
    }
    Wait-DMKey
}

function Show-DMInstallSubMenu {
    Write-Host ''
    Write-Host '[1] Eksik/problemli sürücüleri onar (Repair)'
    Write-Host '[2] Yalnızca eksik sürücüleri kur (Install)'
    Write-Host '[3] Windows Update / yerel depo güncellemeleri (Update)'
    Write-Host '[0] Geri'
    $c = Read-Host 'Seçiminiz'
    if ($null -eq $c) { return }
    $planMode = ''
    switch ($c.Trim()) {
        '1' { $planMode = 'Repair' }
        '2' { $planMode = 'Install' }
        '3' { $planMode = 'Update' }
        default { return }
    }
    $script:Stats = @{ Installed = 0; Updated = 0; Skipped = 0; Failed = 0; PendingVerify = 0; RebootRequired = $false }
    $script:Results.Clear()
    Invoke-DMInstallFlow -PlanMode $planMode
    Show-DMSummary
    if ($script:Opt.ExportJson) { Export-DMReports -Json $true -Html ([bool]$script:Opt.ExportHtml) }
    elseif ($script:Opt.ExportHtml) { Export-DMReports -Json $false -Html $true }
}

function Show-DMSettingsMenu {
    $settings = Read-DMSettings
    while ($true) {
        $onOff = { param($v) if ($v) { 'Açık' } else { 'Kapalı' } }
        Write-Host ''
        Write-Host 'AYARLAR'
        Write-Host ('[1] Offline mod                         : ' + (& $onOff $script:Opt.Offline))
        Write-Host ('[2] Sürücü klasörü                      : ' + $script:Opt.DriversPath)
        Write-Host ('[3] Unattended modda geri yükleme noktası: ' + (& $onOff $script:Opt.CreateRestorePointUnattended))
        Write-Host ('[4] NoReboot                            : ' + (& $onOff $script:Opt.NoReboot))
        Write-Host ('[5] JSON raporu otomatik                : ' + (& $onOff $script:Opt.ExportJson))
        Write-Host ('[6] HTML raporu otomatik                : ' + (& $onOff $script:Opt.ExportHtml))
        Write-Host ('[7] Ayrıntılı çıktı (Verbose)           : ' + (& $onOff ($VerbosePreference -ne 'SilentlyContinue')))
        Write-Host '[0] Geri'
        $c = Read-Host 'Seçiminiz'
        if ($null -eq $c) { return }
        switch ($c.Trim()) {
            '1' {
                $script:Opt.Offline = -not $script:Opt.Offline; $settings.Offline = $script:Opt.Offline
                foreach ($k in @('Internet', 'WUSearch')) { $script:Cache.Remove($k) }
                Save-DMSettings $settings
            }
            '2' {
                $p = Read-Host 'Yeni sürücü klasörü (boş: varsayılan .\Drivers)'
                if ([string]::IsNullOrWhiteSpace($p)) { $script:Opt.DriversPath = Get-DMDefaultDriversPath; $settings.DriversPath = '' }
                else {
                    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p.Trim().Trim('"'))
                    $script:Opt.DriversPath = $resolved; $settings.DriversPath = $resolved
                }
                foreach ($k in @('OfflineRepo', 'OfflineMatches')) { $script:Cache.Remove($k) }
                Save-DMSettings $settings
            }
            '3' { $script:Opt.CreateRestorePointUnattended = -not $script:Opt.CreateRestorePointUnattended; $settings.CreateRestorePointUnattended = $script:Opt.CreateRestorePointUnattended; Save-DMSettings $settings }
            '4' { $script:Opt.NoReboot = -not $script:Opt.NoReboot; $settings.NoReboot = $script:Opt.NoReboot; Save-DMSettings $settings }
            '5' { $script:Opt.ExportJson = -not $script:Opt.ExportJson; $settings.ExportJson = $script:Opt.ExportJson; Save-DMSettings $settings }
            '6' { $script:Opt.ExportHtml = -not $script:Opt.ExportHtml; $settings.ExportHtml = $script:Opt.ExportHtml; Save-DMSettings $settings }
            '7' { if ($VerbosePreference -ne 'SilentlyContinue') { $script:VerbosePreference = 'SilentlyContinue' } else { $script:VerbosePreference = 'Continue' } }
            '0' { return }
            default { Write-DMOut 'Geçersiz seçim.' 'Warn' }
        }
    }
}

function Start-DMMenu {
    while ($true) {
        Show-DMMainMenu
        $choice = Read-Host 'Seçiminiz'
        if ($null -eq $choice) { return }
        switch ($choice.Trim()) {
            '1' { Invoke-DMMenuAction -Name 'HardwareScan' -Action { Invoke-DMHardwareScan } }
            '2' { Invoke-DMMenuAction -Name 'ProblemScan' -Action { Invoke-DMProblemScan } }
            '3' { Invoke-DMMenuAction -Name 'WindowsUpdate' -Action { Invoke-DMWindowsUpdateCheck } }
            '4' { Invoke-DMMenuAction -Name 'Install' -Action { Show-DMInstallSubMenu } }
            '5' { Invoke-DMMenuAction -Name 'Verify' -Action { Invoke-DMModeVerify } }
            '6' {
                Invoke-DMMenuAction -Name 'DriverStore' -Action {
                    $ds = Get-DMDriverStoreAnalysis
                    Show-DMDriverStore -Analysis $ds
                    if (@($ds.Candidates).Count -gt 0 -and $script:Opt.IsAdmin) {
                        if (Read-DMYesNo -Prompt 'Opsiyonel temizlik modülü çalıştırılsın mı?' -Default $false) { Invoke-DMDriverStoreCleanup -Analysis $ds }
                    }
                }
            }
            '7' {
                Invoke-DMMenuAction -Name 'Report' -Action {
                    $null = Search-DMWindowsUpdateDrivers
                    if ($script:LastPlan.Count -eq 0) { $null = New-DMInstallPlan -PlanMode 'Repair' }
                    $null = Get-DMDriverStoreAnalysis
                    Export-DMReports -Json $true -Html $true
                }
            }
            '8' {
                Invoke-DMMenuAction -Name 'DryRun' -Action {
                    $prevDry = $script:Opt.DryRun
                    try { Invoke-DMModeDryRun -PlanMode 'Repair'; Show-DMSummary } finally { $script:Opt.DryRun = $prevDry }
                }
            }
            '9' { Invoke-DMMenuAction -Name 'Settings' -Action { Show-DMSettingsMenu } }
            '0' { return }
            default { Write-DMOut 'Geçersiz seçim.' 'Warn' }
        }
    }
}

#endregion

#region Ana akış

function Resolve-DMOptions {
    param([hashtable]$Bound)
    $settings = Read-DMSettings
    $interactive = Test-DMInteractive
    $resolvedMode = $null
    if ($Bound.ContainsKey('Mode')) { $resolvedMode = Get-DMCanonical -Value $Mode -List $script:ModeNames }
    elseif ($Resume) { $resolvedMode = 'Verify' }
    elseif ($Unattended) { $resolvedMode = 'Unattended' }
    elseif ($DryRun) { $resolvedMode = 'DryRun' }
    elseif ($interactive) { $resolvedMode = 'Menu' }
    else { $resolvedMode = 'Scan' }
    if ($Unattended -and $resolvedMode -ceq 'Menu') { $resolvedMode = 'Unattended' }
    if ($resolvedMode -ceq 'Menu' -and -not $interactive) {
        Write-Warning 'Etkileşimli olmayan oturumda menü açılamaz; Scan modu kullanılıyor.'
        $resolvedMode = 'Scan'
    }
    $drvPath = Get-DMDefaultDriversPath
    if ($Bound.ContainsKey('DriversPath') -and -not [string]::IsNullOrWhiteSpace($DriversPath)) {
        $drvPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($DriversPath)
    } elseif (-not [string]::IsNullOrWhiteSpace($settings.DriversPath)) {
        $drvPath = $settings.DriversPath
    }
    $catFilter = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($Category)) {
        $validKeys = New-DMMap
        foreach ($c in $script:Categories) { $validKeys[(ConvertTo-DMCategoryKey $c)] = $c }
        foreach ($token in $Category.Split(',')) {
            $k = ConvertTo-DMCategoryKey $token
            if ($k.Length -eq 0) { continue }
            if ($validKeys.ContainsKey($k)) { $catFilter.Add($k) }
            else { Write-Warning ("Bilinmeyen kategori yok sayıldı: '" + $token.Trim() + "'. Geçerli: " + ($script:Categories -join ', ')) }
        }
    }
    $isUnattended = $Unattended.IsPresent -or ($resolvedMode -ceq 'Unattended')
    $script:Opt = @{
        Mode                         = $resolvedMode
        Interactive                  = ($interactive -and -not $isUnattended)
        IsAdmin                      = (Test-DMAdmin)
        DryRun                       = ($DryRun.IsPresent -or $resolvedMode -ceq 'DryRun')
        Unattended                   = $isUnattended
        Offline                      = ($Offline.IsPresent -or [bool]$settings.Offline)
        DriversPath                  = $drvPath
        UpdateTimeoutSec             = $UpdateTimeoutSec
        NoReboot                     = ($NoReboot.IsPresent -or [bool]$settings.NoReboot)
        Force                        = $Force.IsPresent
        ExportJson                   = ($ExportJson.IsPresent -or [bool]$settings.ExportJson)
        ExportHtml                   = ($ExportHtml.IsPresent -or [bool]$settings.ExportHtml)
        CreateRestorePoint           = $CreateRestorePoint.IsPresent
        CreateRestorePointUnattended = [bool]$settings.CreateRestorePointUnattended
        CleanDriverStore             = $CleanDriverStore.IsPresent
        DeviceFilter                 = $Device
        CategoryFilter               = $catFilter.ToArray()
    }
}

function Start-DMDriverManager {
    param([hashtable]$Bound)
    Resolve-DMOptions -Bound $Bound
    $m = $script:Opt.Mode

    # 1. adım: yönetici kontrolü ve güvenli otomatik yükseltme (döngü korumalı)
    $needsAdmin = ((@('Repair', 'Install', 'Update', 'Unattended', 'Menu') -contains $m) -and -not $script:Opt.DryRun) -or ($script:Opt.CleanDriverStore -and -not $script:Opt.DryRun)
    if (-not $script:Opt.IsAdmin) {
        if ($needsAdmin -and -not ($m -ceq 'Menu' -and $NoElevate)) {
            if ($Elevated -or $NoElevate) {
                # Döngü koruması: yükseltme zaten denendi veya istenmedi
                Write-Host $script:MsgAdmin -ForegroundColor Red
                $script:ExitCode = 1
                return
            }
            if (Invoke-DMElevation -BoundParameters $Bound -ResolvedMode $m) {
                Write-Host 'Yükseltilmiş pencerede devam ediliyor.' -ForegroundColor Cyan
                $script:ExitCode = 0
                return
            }
            Write-Host $script:MsgAdmin -ForegroundColor Red
            $script:ExitCode = 1
            return
        }
        Write-Host ('Yönetici değil: sınırlı modda devam ediliyor. Tam analiz ve kurulum için ' + $script:MsgAdmin) -ForegroundColor Yellow
    }

    Initialize-DMLog
    Write-DMLog -Level Info -Action 'Start' -Result ('{0} {1} | Mode={2} | DryRun={3} | Admin={4} | PS={5} | Offline={6} | DriversPath={7}' -f $script:ToolName, $script:ToolVersion, $m, $script:Opt.DryRun, $script:Opt.IsAdmin, $PSVersionTable.PSVersion, $script:Opt.Offline, $script:Opt.DriversPath) -Quiet
    Write-Host ''
    Write-Host ('{0} v{1}  |  Mod: {2}{3}  |  PowerShell {4}' -f $script:ToolName, $script:ToolVersion, $m, $(if ($script:Opt.DryRun -and $m -cne 'DryRun') { ' (DryRun)' } else { '' }), $PSVersionTable.PSVersion) -ForegroundColor White
    if ($script:LogFile) { Write-Host ('Log: ' + $script:LogFile) -ForegroundColor DarkGray }

    try {
        # 2-4. adımlar önbelleğe alınır (her sorgu çalıştırma başına bir kez)
        $null = Get-DMSystemInfo
        if ($script:SystemBuild -gt 0 -and $script:SystemBuild -lt 10240) { Write-DMLog -Level Warning -Action 'SystemInfo' -Result 'Windows 10/11 dışı sistem; sonuçlar sınırlı olabilir' }

        $ranResume = $false
        if ($Resume) { Invoke-DMResume; $ranResume = $true }

        switch -CaseSensitive ($m) {
            'Menu' { Start-DMMenu }
            'Scan' { Invoke-DMModeScan }
            'DryRun' { Invoke-DMModeDryRun -PlanMode 'Repair' }
            'Repair' { Invoke-DMInstallFlow -PlanMode 'Repair' }
            'Install' { Invoke-DMInstallFlow -PlanMode 'Install' }
            'Update' { Invoke-DMInstallFlow -PlanMode 'Update' }
            'Unattended' { Invoke-DMInstallFlow -PlanMode 'Repair' }
            'Verify' { if (-not $ranResume) { Invoke-DMModeVerify } }
            'Report' { Invoke-DMModeReport }
        }

        if ($script:Opt.CleanDriverStore -and @('Menu', 'DryRun') -notcontains $m) {
            $ds = Get-DMDriverStoreAnalysis
            Show-DMDriverStore -Analysis $ds
            Invoke-DMDriverStoreCleanup -Analysis $ds
        }

        if ($m -cne 'Menu') {
            Show-DMSummary
            $isInstallMode = (@('Repair', 'Install', 'Update', 'Unattended') -contains $m) -and -not $script:Opt.DryRun -and $script:Opt.IsAdmin
            $wantJson = $script:Opt.ExportJson -or ($m -ceq 'Report') -or $isInstallMode
            $wantHtml = $script:Opt.ExportHtml -or ($m -ceq 'Report')
            Export-DMReports -Json $wantJson -Html $wantHtml
        }
    } catch {
        Write-DMLog -Level Critical -Action 'Main' -Result 'Beklenmeyen hata' -ErrorText ($_.Exception.Message + ' @ ' + $_.InvocationInfo.PositionMessage)
        $script:ExitCode = 1
    } finally {
        Close-DMWUSession
        Write-DMLog -Level Info -Action 'End' -Result ('ExitCode ' + $script:ExitCode) -Quiet
    }
    if ($Elevated -and $script:Opt.Interactive -and $m -cne 'Menu') { $null = Read-Host 'Pencereyi kapatmak için Enter' }
}

Start-DMDriverManager -Bound $PSBoundParameters
exit $script:ExitCode

#endregion
