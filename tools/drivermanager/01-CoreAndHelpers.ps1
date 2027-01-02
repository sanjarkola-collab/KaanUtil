#region Script durumu ve sabitler

$script:ToolName = 'KaanUtil DriverManager'
$script:ToolVersion = '1.0.0'
$script:Inv = [System.Globalization.CultureInfo]::InvariantCulture
$script:RunStart = Get-Date
$script:RunStamp = $script:RunStart.ToString('yyyyMMdd-HHmmss', $script:Inv)
$script:ScriptPath = if ($script:DMEntryScriptPath) { $script:DMEntryScriptPath } else { $PSCommandPath }
if ([string]::IsNullOrEmpty($script:ScriptPath)) { $script:ScriptPath = $MyInvocation.MyCommand.Path }
if ($script:DMEntryBaseDir) { $script:BaseDir = $script:DMEntryBaseDir } elseif ($PSScriptRoot) { $script:BaseDir = $PSScriptRoot } else { $script:BaseDir = (Get-Location).ProviderPath }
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
$script:WUTimedOutSessions = New-Object System.Collections.Generic.List[object]
$script:Opt = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)

# Tüm kimlik/metin haritaları kültürden bağımsız (Türkçe 'I' tuzağına karşı) OrdinalIgnoreCase kullanır.
$script:Cache = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
$script:WUComMap = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
$script:Results = New-Object System.Collections.ArrayList
$script:Stats = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
$script:Stats['Installed'] = 0; $script:Stats['Updated'] = 0; $script:Stats['Skipped'] = 0
$script:Stats['Failed'] = 0; $script:Stats['PendingVerify'] = 0; $script:Stats['RebootRequired'] = $false
$script:LastPlan = @()

$script:ModeNames = @('Scan', 'Repair', 'Install', 'Update', 'Verify', 'Report', 'DryRun', 'Unattended', 'Menu')
$script:Categories = @('Chipset', 'CPU', 'GPU', 'Network', 'Wi-Fi', 'Bluetooth', 'Audio', 'Storage', 'SATA', 'NVMe', 'USB', 'PCI', 'PCIe', 'SMBus', 'Intel MEI', 'Serial IO', 'Card Reader', 'Camera', 'Printer', 'HID', 'Monitor', 'System', 'Unknown')

$script:CategoryPriority = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($pair in @(
        @('Chipset', 1), @('CPU', 1), @('SMBus', 2), @('Intel MEI', 2), @('Serial IO', 2), @('PCI', 2), @('PCIe', 2), @('Unknown', 2),
        @('Storage', 3), @('SATA', 3), @('NVMe', 3), @('Network', 4), @('Wi-Fi', 4), @('USB', 5), @('System', 5), @('GPU', 6),
        @('Audio', 7), @('Bluetooth', 8), @('Card Reader', 9), @('Camera', 9), @('HID', 9), @('Printer', 10), @('Monitor', 10))) {
    $script:CategoryPriority[$pair[0]] = $pair[1]
}

# PCI-SIG / USB-IF üretici kimlikleri (VEN_ / VID_)
$script:VendorIds = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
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
$script:GpuVendorUrls = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param([AllowNull()][string]$Text, [AllowNull()][string]$Value)
    if ([string]::IsNullOrEmpty($Text) -or [string]::IsNullOrEmpty($Value)) { return $false }
    return ($Text.IndexOf($Value, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
}

function New-DMMap {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
    return [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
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
        if (-not [long]::TryParse($part, [System.Globalization.NumberStyles]::Integer, $script:Inv, [ref]$v)) { return $null }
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
    if ($Max -le 3) { return $Text.Substring(0, [math]::Max(0, $Max)) }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
        $text = $text.Replace('"', '')
        if ($text -cnotmatch '^[A-Za-z]:\\$' -and $text -cne '\') { $text = $text.TrimEnd('\') }
        if ($text.EndsWith('\')) { $text = $text + '\' }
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
    if ([string]::IsNullOrWhiteSpace($script:ScriptPath)) {
        Write-Host 'Yükseltme iptal edildi: betik yolu belirlenemedi.' -ForegroundColor Red
        return $false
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

