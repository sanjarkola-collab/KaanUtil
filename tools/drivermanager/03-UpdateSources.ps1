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

function Clear-DMTimedOutWUSession {
    param([switch]$Force)
    if ($null -eq $script:WUTimedOutSessions -or $script:WUTimedOutSessions.Count -eq 0) { return }
    $stillPending = New-Object System.Collections.Generic.List[object]
    foreach ($entry in $script:WUTimedOutSessions) {
        if ($Force -or $entry.Handle.IsCompleted) {
            try { if ($entry.Handle.IsCompleted) { $null = $entry.Ps.EndInvoke($entry.Handle) } } catch { $null = $_ }
            try { $entry.Ps.Dispose() } catch { $null = $_ }
        } else {
            $stillPending.Add($entry)
        }
    }
    $script:WUTimedOutSessions = $stillPending
}

function Close-DMWUSession {
    param([switch]$ForceCleanup)
    Clear-DMTimedOutWUSession -Force:$ForceCleanup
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
                try {
                    try { $searcher.Online = $true } catch { $null = $_ }
                    [pscustomobject]@{ Session = $session; Result = $searcher.Search($criteria) }
                } finally {
                    if ($null -ne $searcher -and [System.Runtime.InteropServices.Marshal]::IsComObject($searcher)) {
                        try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($searcher) } catch { $null = $_ }
                    }
                }
            }).AddArgument($Criteria).AddArgument($ClientName)
        $handle = $ps.BeginInvoke()
        if (-not $handle.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds($TimeoutSec))) {
            # Takılı COM çağrısı CLR ThreadPool'da PS ScriptBlock çalıştırmadan izleme listesinde tutulur
            $null = $ps.BeginStop($null, $null)
            if ($null -eq $script:WUTimedOutSessions) {
                $script:WUTimedOutSessions = New-Object System.Collections.Generic.List[object]
            }
            $script:WUTimedOutSessions.Add([pscustomobject]@{ Ps = $ps; Handle = $handle })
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Internal DriverManager API contract.')]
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
    $searchResult = $null
    $updatesColl = $null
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
        $updatesColl = $searchResult.Updates
        $count = 0
        try { $count = [int]$updatesColl.Count } catch { $count = 0 }
        for ($i = 0; $i -lt $count; $i++) {
            $u = $null
            $keptUpdate = $false
            try {
                $u = $updatesColl.Item($i)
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
                $keptUpdate = $true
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
            } finally {
                if (-not $keptUpdate -and $null -ne $u -and [System.Runtime.InteropServices.Marshal]::IsComObject($u)) {
                    try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($u) } catch { $null = $_ }
                }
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
    } finally {
        if ($null -ne $updatesColl -and [System.Runtime.InteropServices.Marshal]::IsComObject($updatesColl)) {
            try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($updatesColl) } catch { $null = $_ }
        }
        if ($null -ne $searchResult -and [System.Runtime.InteropServices.Marshal]::IsComObject($searchResult)) {
            try { [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($searchResult) } catch { $null = $_ }
        }
    }
    return $res
}

function New-DMOpResult {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Pure in-memory result object builder.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Pure string parser helper.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Internal DriverManager API contract.')]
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
    $provider = if ($ver.ContainsKey('Provider')) { Resolve-DMInfString ([string]$ver['Provider']) $strings } else { '' }
    $class = if ($ver.ContainsKey('Class')) { Resolve-DMInfString ([string]$ver['Class']) $strings } else { '' }
    $driverVer = if ($ver.ContainsKey('DriverVer')) { Resolve-DMInfString ([string]$ver['DriverVer']) $strings } else { '' }
    $dvDate = ''; $dvVersion = ''
    if ($driverVer) {
        $dvParts = $driverVer.Split(',')
        $dvDate = $dvParts[0].Trim()
        if ($dvParts.Count -ge 2) { $dvVersion = $dvParts[1].Trim() }
    }
    $catalog = ''
    $catKeys = New-Object System.Collections.Generic.List[string]
    $archPrefix = 'CatalogFile.NT' + $Arch + '.'
    $buildCatKeys = @($ver.Keys | Where-Object {
        $kStr = [string]$_
        $kStr.StartsWith($archPrefix, [StringComparison]::OrdinalIgnoreCase) -and (Test-DMInfDecoration -Decoration $kStr.Substring('CatalogFile.'.Length) -Arch $Arch -Build $Build)
    } | Sort-Object Length -Descending)
    foreach ($bk in $buildCatKeys) { $catKeys.Add([string]$bk) }
    foreach ($ck in @(('CatalogFile.NT' + $Arch), 'CatalogFile.NT', 'CatalogFile')) {
        if (-not $catKeys.Contains($ck)) { $catKeys.Add($ck) }
    }
    foreach ($ck in $catKeys) {
        if ($ver.ContainsKey($ck) -and $ver[$ck]) { $catalog = Resolve-DMInfString ([string]$ver[$ck]) $strings; break }
    }
    $folder = [System.IO.Path]::GetDirectoryName($Path)
    $catalogPath = ''
    if ($catalog) {
        $folderFull = [System.IO.Path]::GetFullPath($folder).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
        $candidateCat = if ([System.IO.Path]::IsPathRooted($catalog)) {
            [System.IO.Path]::GetFullPath($catalog)
        } else {
            [System.IO.Path]::GetFullPath((Join-Path $folder $catalog))
        }
        if ($candidateCat.StartsWith($folderFull, [StringComparison]::OrdinalIgnoreCase)) {
            $catalogPath = $candidateCat
        } else {
            Write-DMLog -Level Warning -Action 'OfflineRepo' -Driver ([System.IO.Path]::GetFileName($Path)) -Source $catalog -Result 'CatalogFile dizin disina cikiyor (engellendi)' -Quiet
        }
    }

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
    $files = @(Get-ChildItem -LiteralPath $path -Recurse -File -Filter '*.inf' -ErrorAction SilentlyContinue |
        Where-Object { [string]::Equals($_.Extension, '.inf', [StringComparison]::OrdinalIgnoreCase) })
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
            $folderFull = [System.IO.Path]::GetFullPath([string]$Package.Folder).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
            $catFull = [System.IO.Path]::GetFullPath([string]$Package.CatalogFile)
            if (-not $catFull.StartsWith($folderFull, [StringComparison]::OrdinalIgnoreCase)) {
                $r.Status = 'PathTraversal'
                $r.Trusted = $false
                $r.Detail = 'Katalog dosyası paket klasörü dışında: ' + $catFull
            } else {
                $sig = Get-AuthenticodeSignature -LiteralPath $catFull -ErrorAction Stop
                $r.Status = [string]$sig.Status
                if ($null -ne $sig.SignerCertificate) { $r.Signer = [string]$sig.SignerCertificate.Subject }
                $r.IsWhql = Test-DMMatch $r.Signer 'Microsoft Windows Hardware Compatibility Publisher|CN=Microsoft Windows\b'
                $r.Trusted = ($r.Status -ceq 'Valid')
                $r.Detail = [string]$sig.StatusMessage
                if ($r.Trusted -and (Get-Command -Name 'Test-FileCatalog' -ErrorAction SilentlyContinue)) {
                    $catRes = Test-FileCatalog -CatalogFilePath $catFull -Path $Package.Folder -Detailed -ErrorAction Stop
                    $infHashMatches = $false
                    if ($catRes.Status -eq 'Valid') {
                        $infHashMatches = $true
                    } else {
                        $hasMismatch = ($null -ne $catRes.PSObject.Properties['HashMismatch'] -and $catRes.HashMismatch -and @($catRes.HashMismatch).Count -gt 0)
                        $hasUncatalogedCode = $false
                        if (-not $hasMismatch -and $catRes.CatalogItems -and $catRes.PathItems) {
                            $codeExtRx = [regex]::new('\.(sys|dll|exe|drv|ocx|cpl|scr|cat|msi|ps1|bat|cmd|vbs)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
                            $catNormMap = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                            foreach ($ckItem in $catRes.CatalogItems.Keys) {
                                $ckNorm = ([string]$ckItem).Replace('/', '\').TrimStart('\')
                                $catNormMap[$ckNorm] = [string]$catRes.CatalogItems[$ckItem]
                            }
                            foreach ($pkItem in $catRes.PathItems.Keys) {
                                $pkNorm = ([string]$pkItem).Replace('/', '\').TrimStart('\')
                                if ($catNormMap.ContainsKey($pkNorm)) {
                                    if (-not [string]::Equals($catNormMap[$pkNorm], [string]$catRes.PathItems[$pkItem], [StringComparison]::OrdinalIgnoreCase)) {
                                        $hasMismatch = $true
                                        break
                                    }
                                } elseif ($codeExtRx.IsMatch($pkNorm)) {
                                    $hasUncatalogedCode = $true
                                    break
                                }
                            }
                            if (-not $hasUncatalogedCode) {
                                $infNorm = ([string]$Package.InfName).Replace('/', '\').TrimStart('\')
                                $catKey = @($catRes.CatalogItems.Keys | Where-Object {
                                    $kNorm = ([string]$_).Replace('/', '\').TrimStart('\')
                                    [string]::Equals($kNorm, $infNorm, [StringComparison]::OrdinalIgnoreCase)
                                }) | Select-Object -First 1
                                $pathKey = @($catRes.PathItems.Keys | Where-Object {
                                    $kNorm = ([string]$_).Replace('/', '\').TrimStart('\')
                                    [string]::Equals($kNorm, $infNorm, [StringComparison]::OrdinalIgnoreCase)
                                }) | Select-Object -First 1
                                if (-not $catKey -and -not $infNorm.Contains('\')) {
                                    $catMatches = @($catRes.CatalogItems.Keys | Where-Object { [string]::Equals([System.IO.Path]::GetFileName([string]$_), $infNorm, [StringComparison]::OrdinalIgnoreCase) })
                                    $pathMatches = @($catRes.PathItems.Keys | Where-Object { [string]::Equals([System.IO.Path]::GetFileName([string]$_), $infNorm, [StringComparison]::OrdinalIgnoreCase) })
                                    if ($catMatches.Count -eq 1 -and $pathMatches.Count -eq 1) {
                                        $catKey = $catMatches[0]
                                        $pathKey = $pathMatches[0]
                                    }
                                }
                                if ($catKey -and $pathKey -and [string]::Equals([string]$catRes.CatalogItems[$catKey], [string]$catRes.PathItems[$pathKey], [StringComparison]::OrdinalIgnoreCase)) {
                                    $infHashMatches = $true
                                }
                            }
                        }
                    }
                    if (-not $infHashMatches) {
                        $r.Trusted = $false
                        $r.Status = 'CatalogMismatch'
                        $r.Detail = "INF ($($Package.InfName)) katalog özet doğrulamasından geçemedi ($($catRes.Status))."
                    }
                }
            }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Internal DriverManager API contract.')]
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

