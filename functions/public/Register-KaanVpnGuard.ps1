function Register-KaanVpnGuard {
    <#
    .SYNOPSIS
        VPN tuneli acildiginda GoodbyeDPI servisini beklemeye alan gercek bir
        arka plan izleyicisi kurar.
    .DESCRIPTION
        Bulgu K-04 duzeltmesi. Onceki surumde bu ozelligin TAMAMI su tek satirdi:

            if ($EnableVpnGuard) { Write-KaanUiLog ... "VPN Guard gorevi kaydedildi." }

        Yani gorev de, izleyici de, servis de yoktu - yalnizca basarili gorunen
        bir log satiri vardi. Uc preset ("Normal", "Advanced", "Gaming") bu
        olmayan korumayi "vpnGuard": true diyerek vaat ediyordu.

        Bu surum: SYSTEM olarak calisan, acilista ve oturum acildiginda
        baslayan, coktugunde 3 kez yeniden denenen bir zamanlanmis gorev kurar.
        Izleyici her turda VPN ve servis durumunu yeniden okur: VPN acikken
        calisir durumdaki servisi (acilista gec baslayan ya da yeniden kurulan
        dahil) durdurur, VPN kapaninca yalnizca kendi durdurdugu servisi baslatir.
        Yeniden kayitta calisan eski izleyici durdurulur ki yeni govde devreye girsin.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [ValidatePattern('(?-i)^$|^[A-Za-z0-9_.-]{1,128}$')]
        [string]$ServiceName = '',
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Unregister-KaanVpnGuard -DryRun:$isDryRun)
    }

    $guardCfg  = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.VpnGuard } else { $null }
    $svcCfg    = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.Service }  else { $null }

    $taskName    = if ($guardCfg -and $guardCfg.taskName)   { [string]$guardCfg.taskName }   else { "KaanUtil_VpnGuard" }
    $pollSeconds = if ($guardCfg -and $guardCfg.pollSeconds){ [math]::Max([int]$guardCfg.pollSeconds, 1) } else { 5 }
    if ([string]::IsNullOrWhiteSpace($ServiceName)) {
        $ServiceName = if ($svcCfg -and $svcCfg.name) { [string]$svcCfg.name } else { "GoodbyeDPI_KaanSuite" }
    }
    if ($ServiceName -cnotmatch '^[A-Za-z0-9_.-]{1,128}$') {
        Write-KaanUiLog -Level "ERROR" -Component "VpnGuard" -Message "Gecersiz servis adi reddedildi: $ServiceName"
        return $false
    }

    $patterns = @(
        'WireGuard','OpenVPN','TAP-Windows','Wintun','Cisco AnyConnect',
        'WAN Miniport (IKEv2)','WAN Miniport (SSTP)','ProtonVPN','wgproton','Mullvad',
        'NordLynx','Cloudflare WARP','Surfshark','ExpressVPN'
    )
    if ($guardCfg -and $guardCfg.adapterPatterns) { $patterns = @($guardCfg.adapterPatterns) }

    $guardDir    = "$env:ProgramData\KaanToolbox\VpnGuard"
    $guardScript = Join-Path $guardDir "KaanVpnGuard.ps1"

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "VpnGuard" -Message "[DryRun] '$taskName' gorevi ve izleyici '$guardScript' olusturulacak ($($patterns.Count) VPN deseni, $pollSeconds sn araligla)."
        return $true
    }

    try {
        # The watcher runs as SYSTEM from this directory. With the inherited ProgramData rights a
        # standard user can add files here, and one who created the directory first owns it and
        # could rewrite the script, so it is hardened like the GoodbyeDPI install directory.
        if (-not (Set-KaanSecureDirectory -Path $guardDir -Component "VpnGuard")) {
            throw "VPN Guard dizini guvenli sekilde hazirlanamadi: $guardDir"
        }
        # A script already there keeps the owner it had before the directory was hardened;
        # it is replaced by a new file rather than overwritten in place
        Remove-Item -LiteralPath $guardScript -Force -ErrorAction SilentlyContinue

        # --------- Izleyici govdesi (yer tutuculari asagida degistirilir) ---------
        $body = @'
$ErrorActionPreference = "Continue"
$svc      = '__SERVICE__'
$patterns = __PATTERNS__
$poll     = __POLL__
$log      = "$env:ProgramData\KaanToolbox\VpnGuard\vpnguard.log"
$flag     = "$env:ProgramData\KaanToolbox\VpnGuard\paused-by-guard.flag"

function Write-GuardLog {
    param([string]$Message)
    try {
        $line = "{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $Message
        Add-Content -LiteralPath $log -Value $line -Encoding UTF8
        # Gunluk dosyasini 512 KB ile sinirla
        $item = Get-Item -LiteralPath $log
        if ($item.Length -gt 524288) {
            $tail = Get-Content -LiteralPath $log -Tail 500
            Set-Content -LiteralPath $log -Value $tail -Encoding UTF8
        }
    } catch {
        # This script runs on its own as SYSTEM, without KaanUtil's functions; a log that cannot
        # be written has nowhere else to be reported
        $null = $_
    }
}

function Test-VpnActive {
    $virtual = Get-NetAdapter -ErrorAction SilentlyContinue |
               Where-Object { $_.Status -eq "Up" -and $_.Virtual -eq $true }
    foreach ($adapter in $virtual) {
        foreach ($p in $patterns) {
            # OrdinalIgnoreCase: SYSTEM gorevi de tr-TR'de calisir; -like 'WIREGUARD' adini 'WireGuard' ile eslestiremiyordu
            if (([string]$adapter.InterfaceDescription).IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                ([string]$adapter.Name).IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
        }
    }
    return $false
}

Write-GuardLog "KaanUtil VPN Guard basladi. Izlenen servis: $svc, aralik: $poll sn."
# Durum her turda yeniden okunur; yalnizca VPN degistiginde bakmak yetmez.
# Acilista servis izleyiciden sonra baslarsa ya da VPN acikken yeniden
# kurulup baslatilirsa, bir sonraki turda yine beklemeye alinir.
function Invoke-GuardTick {
    $service = Get-Service -Name $svc -ErrorAction SilentlyContinue
    if ($null -eq $service) { return }
    $status = [string]$service.Status

    if (Test-VpnActive) {
        if ($status -eq "Running" -or $status -eq "StartPending") {
            New-Item -Path $flag -ItemType File -Force | Out-Null
            Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
            Write-GuardLog "VPN tuneli algilandi -> $svc beklemeye alindi (WinDivert cakismasi onlendi)."
        }
    }
    elseif (Test-Path -LiteralPath $flag) {
        if ($status -ne "Running") {
            Start-Service -Name $svc -ErrorAction SilentlyContinue
            $afterSvc = Get-Service -Name $svc -ErrorAction SilentlyContinue
            if ($null -ne $afterSvc -and [string]$afterSvc.Status -eq "Running") {
                Write-GuardLog "VPN kapandi -> $svc yeniden baslatildi."
                Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue
            } else {
                Write-GuardLog "VPN kapandi ancak $svc baslatilamadi; sonraki turda yeniden denenecek."
            }
        } else {
            Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue
        }
    }
}

while ($true) {
    Invoke-GuardTick
    Start-Sleep -Seconds $poll
}
'@

        $patternLiteral = "@(" + (($patterns | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ',') + ")"
        $safeServiceLiteral = ($ServiceName -replace "'", "''")
        $body = $body.Replace('__SERVICE__',  $safeServiceLiteral)
        $body = $body.Replace('__PATTERNS__', $patternLiteral)
        $body = $body.Replace('__POLL__',     [string]$pollSeconds)

        $prevGuardSvcFile = Join-Path $guardDir 'guarded-service.txt'
        $prevGuardSvc = if (Test-Path -LiteralPath $prevGuardSvcFile -PathType Leaf) { ([IO.File]::ReadAllText($prevGuardSvcFile, [Text.Encoding]::UTF8)).Trim() } else { '' }
        [IO.File]::WriteAllText($guardScript, $body, (New-Object Text.UTF8Encoding($false)))
        [IO.File]::WriteAllText($prevGuardSvcFile, $ServiceName, (New-Object Text.UTF8Encoding($false)))

        # --------- Zamanlanmis gorev ---------
        # Yalnizca -AtStartup yetersizdir: kullanici oturum acmadan once VPN
        # istemcileri baslamayabilir. Iki tetikleyici birlikte kullanilir.
        $psExePath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $action = New-ScheduledTaskAction -Execute $psExePath `
                  -Argument ("-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"{0}`"" -f $guardScript)

        $triggers  = @(
            (New-ScheduledTaskTrigger -AtStartup),
            (New-ScheduledTaskTrigger -AtLogOn)
        )
        $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
        $settings  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
                     -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) `
                     -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew

        # Calisan eski izleyiciyi durdur: -MultipleInstances IgnoreNew yuzunden
        # Start-ScheduledTask yeni govdeyi baslatmaz, eski kod calismaya devam ederdi.
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        try {
            $oldProcs = @(Get-CimInstance -ClassName 'Win32_Process' -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
                Where-Object { [string]$_.CommandLine -and ([string]$_.CommandLine).IndexOf($guardScript, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
            foreach ($op in $oldProcs) {
                Stop-Process -Id ([int]$op.ProcessId) -Force -ErrorAction SilentlyContinue
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "VpnGuard" -Message "Eski VPN Guard sureci durdurulamadi: $($_.Exception.Message)"
        }
        $staleFlag = Join-Path $guardDir 'paused-by-guard.flag'
        if (-not [string]::IsNullOrWhiteSpace($prevGuardSvc) -and -not [string]::Equals($prevGuardSvc, $ServiceName, [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $staleFlag)) {
            Remove-Item -LiteralPath $staleFlag -Force -ErrorAction SilentlyContinue
        }

        Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $triggers `
            -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null

        Start-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue

        # Gercekten kayitli mi? "Kaydedildi" demeden once DOGRULA.
        $registered = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        if (-not $registered) {
            throw "Gorev kaydedildi gorunuyor ancak Get-ScheduledTask ile bulunamadi."
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "VpnGuard" -Message "VPN Guard kuruldu ve dogrulandi: '$taskName' (SYSTEM, acilis + oturum acma, $($patterns.Count) VPN deseni)."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "VpnGuard" -Message "VPN Guard kurulamadi: $($_.Exception.Message)"
        return $false
    }
}


function Unregister-KaanVpnGuard {
    <#
    .SYNOPSIS
        VPN Guard gorevini ve izleyici dosyalarini kaldirir.
    .DESCRIPTION
        Kural 1 geregi her Register-* icin calisan bir geri alma yolu.
        Guard tarafindan duraklatilmis servis varsa geri baslatir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $guardCfg = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.VpnGuard } else { $null }
    $svcCfg   = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.Service }  else { $null }
    $taskName    = if ($guardCfg -and $guardCfg.taskName) { [string]$guardCfg.taskName } else { "KaanUtil_VpnGuard" }
    $serviceName = if ($svcCfg  -and $svcCfg.name)        { [string]$svcCfg.name }       else { "GoodbyeDPI_KaanSuite" }

    $guardDir = "$env:ProgramData\KaanToolbox\VpnGuard"
    $flag     = Join-Path $guardDir "paused-by-guard.flag"
    $svcFile  = Join-Path $guardDir "guarded-service.txt"
    if (Test-Path -LiteralPath $svcFile -PathType Leaf) {
        $persistedSvc = ([IO.File]::ReadAllText($svcFile, [Text.Encoding]::UTF8)).Trim()
        if ($persistedSvc -cmatch '^[A-Za-z0-9_.-]{1,128}$') {
            $serviceName = $persistedSvc
        }
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "VpnGuard" -Message "[DryRun] '$taskName' gorevi ve '$guardDir' kaldirilacak."
        return $true
    }

    try {
        # Once calisan izleyiciyi durdur: gorev silinse de surec calismaya devam
        # eder ve asagida baslatilan servisi VPN acikken yeniden durdururdu.
        Stop-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        try {
            $oldProcs = @(Get-CimInstance -ClassName 'Win32_Process' -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue |
                Where-Object { [string]$_.CommandLine -and ([string]$_.CommandLine).IndexOf($guardScript, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
            foreach ($op in $oldProcs) {
                Stop-Process -Id ([int]$op.ProcessId) -Force -ErrorAction SilentlyContinue
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "VpnGuard" -Message "Eski VPN Guard sureci durdurulamadi: $($_.Exception.Message)"
        }
        $staleFlag = Join-Path $guardDir 'paused-by-guard.flag'
        if (-not [string]::IsNullOrWhiteSpace($prevGuardSvc) -and -not [string]::Equals($prevGuardSvc, $ServiceName, [StringComparison]::OrdinalIgnoreCase) -and (Test-Path -LiteralPath $staleFlag)) {
            Remove-Item -LiteralPath $staleFlag -Force -ErrorAction SilentlyContinue
        }
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue

        try {
            $lingering = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'powershell.exe' OR Name = 'pwsh.exe'" -ErrorAction SilentlyContinue |
                         Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf('KaanVpnGuard.ps1', [StringComparison]::OrdinalIgnoreCase) -ge 0 }
            foreach ($proc in @($lingering)) {
                Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "VpnGuard" -Message "KaanVpnGuard sureci sonlandirilamadi: $($_.Exception.Message)"
        }

        # Guard servisi duraklattiysa geri ac; kullanici DPI'siz kalmasin.
        if (Test-Path -LiteralPath $flag) {
            Start-Service -Name $serviceName -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $flag -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "INFO" -Component "VpnGuard" -Message "Guard tarafindan duraklatilmis servis geri baslatildi."
        }

        Remove-Item -LiteralPath $guardDir -Recurse -Force -ErrorAction SilentlyContinue

        if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "VpnGuard" -Message "'$taskName' gorevi hala kayitli gorunuyor."
            return $false
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "VpnGuard" -Message "VPN Guard kaldirildi."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "VpnGuard" -Message "VPN Guard kaldirilamadi: $($_.Exception.Message)"
        return $false
    }
}
