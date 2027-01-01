#region Kurulum planı, restore point, kurulum ve doğrulama

function New-DMInstallPlan {
    # 10-12. adımlar: sınıflandırma, öncelik, kaynak seçimi. "Her şeyi güncelle" yok.
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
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
            $targetIds = @($item.InstanceIds | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
            if ($targetIds.Count -eq 0 -and $item.PSObject.Properties['MatchedInstanceIds']) { $targetIds = @($item.MatchedInstanceIds) }
            if ($targetIds.Count -eq 0 -and $item.PSObject.Properties['InstanceId'] -and $item.InstanceId) { $targetIds = @($item.InstanceId) }
            $oemInfs = @($invList | Where-Object { $targetIds -contains $_.InstanceId -and (Test-DMMatch ([string]$_.InfName) '^oem\d+\.inf$') } | Select-Object -ExpandProperty InfName -Unique)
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
        $tmpState = $script:StateFile + '.tmp.' + [guid]::NewGuid().ToString('N').Substring(0, 8)
        try {
            [System.IO.File]::WriteAllText($tmpState, $json, $script:Utf8NoBom)
            if ([System.IO.File]::Exists($script:StateFile)) {
                [System.IO.File]::Replace($tmpState, $script:StateFile, [NullString]::Value, $true)
            } else {
                [System.IO.File]::Move($tmpState, $script:StateFile)
            }
        } finally {
            if ([System.IO.File]::Exists($tmpState)) {
                try { [System.IO.File]::Delete($tmpState) } catch { $null = $_ }
            }
        }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
    return [pscustomobject]@{ Offline = $false; DriversPath = ''; NoReboot = $false; ExportJson = $false; ExportHtml = $false; CreateRestorePointUnattended = $false }
}

function Read-DMSettings {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
    $backupRoot = Join-Path $script:StateDir ('DriverStoreBackup\' + $script:RunStamp)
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

