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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
        $stateRebootReq = ($null -ne $state.PSObject.Properties['RebootRequired'] -and [bool]$state.RebootRequired)
        if ($stateRebootReq -and $null -ne $lastRun -and $boot -is [datetime]) {
            if ($boot -gt $lastRun.ToLocalTime()) { Write-DMOut ('  Son çalıştırmadan sonra yeniden başlatma yapıldı (' + (Format-DMDateTime $boot) + ').') 'Good' }
            else { Write-DMOut '  Önceki kurulum yeniden başlatma bekliyor.' 'Warn' }
        }
    } else {
        Write-DMOut '  State dosyası yok; yalnızca güncel durum doğrulanıyor.' 'Dim'
    }
    $stillPending = New-Object System.Collections.ArrayList
    $statePending = if ($null -ne $state -and $null -ne $state.PSObject.Properties['PendingVerification']) { $state.PendingVerification } else { $null }
    if ($statePending) {
        Write-DMOut ''
        Write-DMOut '  Bekleyen doğrulamalar:' 'Info'
        foreach ($p in @($statePending)) {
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
    $stateProblem = if ($null -ne $state -and $null -ne $state.PSObject.Properties['ProblemDevices']) { $state.ProblemDevices } else { $null }
    if ($stateProblem) {
        $nowMap = New-DMMap
        foreach ($d in @(Get-DMProblemSnapshot)) { $nowMap[$d.InstanceId] = $d }
        $resolved = @($stateProblem | Where-Object { -not $nowMap.ContainsKey([string]$_.InstanceId) })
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
        if ($null -ne $state -and $null -ne $state.PSObject.Properties['History'] -and $state.History) { $history = @($state.History) }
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
                foreach ($k in @('Internet', 'WUSearch')) { $null = $script:Cache.Remove($k) }
                Save-DMSettings $settings
            }
            '2' {
                $p = Read-Host 'Yeni sürücü klasörü (boş: varsayılan .\Drivers)'
                if ([string]::IsNullOrWhiteSpace($p)) { $script:Opt.DriversPath = Get-DMDefaultDriversPath; $settings.DriversPath = '' }
                else {
                    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($p.Trim().Trim('"'))
                    $script:Opt.DriversPath = $resolved; $settings.DriversPath = $resolved
                }
                foreach ($k in @('OfflineRepo', 'OfflineMatches')) { $null = $script:Cache.Remove($k) }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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
        Close-DMWUSession -ForceCleanup
        Write-DMLog -Level Info -Action 'End' -Result ('ExitCode ' + $script:ExitCode) -Quiet
    }
    if ($Elevated -and $script:Opt.Interactive -and $m -cne 'Menu') { $null = Read-Host 'Pencereyi kapatmak için Enter' }
}
