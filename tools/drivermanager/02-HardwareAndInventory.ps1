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
    $iar = $null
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
        if ($null -ne $iar -and $null -ne $iar.AsyncWaitHandle) { try { $iar.AsyncWaitHandle.Close() } catch { Write-Verbose 'WaitHandle kapatılamadı.' } }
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
        $wuSys = $null
        try {
            $wuSys = New-Object -ComObject 'Microsoft.Update.SystemInfo' -ErrorAction Stop
            if ($wuSys.RebootRequired) { if (-not $sys.Contains('WindowsUpdate')) { $sys.Add('WindowsUpdate') } }
        } catch {
            Write-Verbose 'Microsoft.Update.SystemInfo okunamadı.'
        } finally {
            if ($null -ne $wuSys -and [System.Runtime.InteropServices.Marshal]::IsComObject($wuSys)) {
                try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($wuSys) } catch { Write-Verbose 'SystemInfo COM bırakılamadı.' }
            }
        }
        $script:Cache['PendingRebootSystem'] = $sys.ToArray()
        foreach ($x in $sys) { $reasons.Add($x) }
    }
    if ($script:Stats.RebootRequired) { $reasons.Add('DriverManager') }
    return [pscustomobject]@{ Pending = ($reasons.Count -gt 0); Reasons = $reasons.ToArray() }
}

#endregion

#region PnP cihaz envanteri ve sınıflandırma

function Get-DMRawDevices {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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

