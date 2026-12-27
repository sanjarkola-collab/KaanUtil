function Invoke-KaanPersistenceScan {
    <#
    .SYNOPSIS
        Kalicilik (persistence) ve WMI olay aboneligi taramasi - TAMAMEN SALT OKUNUR.
    .DESCRIPTION
        DENETIM BULGUSU 2 DUZELTMESI: CrysisConfig sekmesindeki
        'WPFRunPersistenceScan' dugmesinin HICBIR yerde isleyicisi yoktu -
        ne main.ps1'de, ne Invoke-KaanCrysisConfigAction switch'inde, ne de
        crysisconfig.json'da. Dugmeye basmak hicbir sey yapmiyordu.

        Taranan teknikler last-byte/PersistenceSniper'in 60 teknik katalogundan
        secilmis, en yuksek sinyalli olanlardir. HICBIR YERE YAZMAZ.
    .OUTPUTS
        PSCustomObject[] - Technique, Location, Name, Value, Risk
    #>
    [CmdletBinding()]
    param(
        [switch]$IncludeLowSignal,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $startMsg = if ($isDryRun) { "[DryRun] Kalicilik taramasi basliyor (salt okunur)..." } else { "Kalicilik taramasi basliyor (salt okunur)..." }
    Write-KaanUiLog -Level "INFO" -Component "Persistence" -Message $startMsg

    $findings = New-Object System.Collections.Generic.List[object]

    function Add-KaanFinding {
        param([string]$Technique, [string]$Location, [string]$Name, [string]$Value, [string]$Risk = "info")
        $findings.Add([pscustomobject]@{
            Technique = $Technique; Location = $Location; Name = $Name; Value = $Value; Risk = $Risk
        })
    }

    # Windows'un kendi imzali yollari - gurultuyu azaltmak icin.
    #
    # KULTUR TUZAGI: bu liste onceden bir regex'ti ve -match ile karsilastiriliyordu.
    # -match'in buyuk/kucuk harf esitligi GECERLI KULTURE gore yapilir; tr-TR'de
    # 'I'.ToLower() noktasiz 'ı' oldugu icin OLCULDU:
    #     'C:\WINDOWS\system32\x.exe' -match 'C:\\Windows'  ->  False
    # Yani buyuk harfle yazilmis MESRU Windows autorun girdileri "review" olarak
    # yanlis pozitif isaretleniyordu. Guvenlik araci surekli yanlis alarm verirse
    # kullanici gercek bulguyu da gormez.
    #
    # Ayrica yollar sabit "C:" ile kodlanmisti; sistem surucusu C: olmayan
    # kurulumlarda hicbir sey guvenilir sayilmazdi. Artik ortamdan turetilir ve
    # karsilastirma ORDINAL yapilir.
    $trustedPrefixes = @('%SystemRoot%', '%windir%')
    foreach ($envPath in @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not [string]::IsNullOrWhiteSpace($envPath)) { $trustedPrefixes += $envPath }
    }

    function Test-KaanTrustedPath {
        param([string]$Value)
        if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
        $candidate = $Value.TrimStart('"', ' ')
        foreach ($prefix in $trustedPrefixes) {
            if ($candidate.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }

    # ---------- 1. Run / RunOnce (T1547.001) ----------
    $runPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce',
        'HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\RunOnce',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'
    )
    foreach ($path in $runPaths) {
        try {
            if (-not (Test-Path -LiteralPath $path)) { continue }
            $props = Get-ItemProperty -LiteralPath $path -ErrorAction Stop
            foreach ($prop in $props.PSObject.Properties) {
                if ($prop.Name -like 'PS*') { continue }
                $value = [string]$prop.Value
                $risk = if ((Test-KaanTrustedPath -Value $value)) { 'info' } else { 'review' }
                if ($risk -eq 'info' -and -not $IncludeLowSignal) { continue }
                        Add-KaanFinding -Technique 'Run Key (T1547.001)' -Location $path -Name $prop.Name -Value $value -Risk $risk
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "Okunamadi ($path): $($_.Exception.Message)"
        }
    }

    # ---------- 2. Image File Execution Options Debugger (T1546.012) ----------
    # Bu anahtarin altindaki "Debugger" degeri, hedef exe yerine baska bir program
    # calistirir. Mesru kullanimi nadirdir; her bulgu incelenmelidir.
    # IFEO 64/32 bit gorunumlerde paylasilan bir anahtardir: Wow6432Node ayni degeri yansitir ve her kayit
    # iki kez listeleniyordu. Debugger=systray.exe (bos is yapan Windows programi) bir programin
    # calismasini ENGELLEMENIN bilinen yoludur (temizlik araclari Office'in ai.exe'si icin kullanir);
    # arka kapi degil inceleme bulgusudur. Yalniz ciplak ad ya da System32 yolu sayilir: baska bir
    # klasordeki systray.exe adli program hala yuksek risktir.
    $seenIfeo = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $ifeoBlockers = @('systray.exe', (Join-Path $env:SystemRoot 'System32\systray.exe'), '%SystemRoot%\System32\systray.exe', '%windir%\System32\systray.exe')
    foreach ($ifeoRoot in @(
        'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options',
        'HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
    )) {
        try {
            if (-not (Test-Path -LiteralPath $ifeoRoot)) { continue }
            Get-ChildItem -LiteralPath $ifeoRoot -ErrorAction Stop | ForEach-Object {
                $dbg = (Get-ItemProperty -LiteralPath $_.PSPath -Name 'Debugger' -ErrorAction SilentlyContinue).Debugger
                if (-not $dbg) { return }
                if (-not $seenIfeo.Add("$($_.PSChildName)|$dbg")) { return }
                $target = ([string]$dbg).Trim().Trim('"')
                $isBlocker = @($ifeoBlockers | Where-Object { [string]::Equals($_, $target, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                if ($isBlocker) {
                    Add-KaanFinding -Technique 'IFEO Engelleme (T1546.012)' -Location $_.PSPath -Name $_.PSChildName -Value "$dbg (programin calismasi engellenmis)" -Risk 'review'
                } else {
                    Add-KaanFinding -Technique 'IFEO Debugger (T1546.012)' -Location $_.PSPath -Name $_.PSChildName -Value $dbg -Risk 'high'
                }
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "IFEO okunamadi: $($_.Exception.Message)"
        }
    }

    # ---------- 3. AppInit_DLLs (T1546.010) ----------
    foreach ($appInit in @(
        'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Windows',
        'HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Windows'
    )) {
        try {
            $props = Get-ItemProperty -LiteralPath $appInit -ErrorAction SilentlyContinue
            if ($props -and -not [string]::IsNullOrWhiteSpace([string]$props.AppInit_DLLs)) {
                Add-KaanFinding -Technique 'AppInit_DLLs (T1546.010)' -Location $appInit -Name 'AppInit_DLLs' -Value ([string]$props.AppInit_DLLs) -Risk 'high'
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "AppInit okunamadi: $($_.Exception.Message)"
        }
    }

    # ---------- 4. Winlogon Userinit / Shell (T1547.004) ----------
    try {
        $wl = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' -ErrorAction Stop

        # Ayni kultur+surucu tuzagi burada 'high' seviyeli YANLIS ALARM uretiyordu:
        # tr-TR'de 'C:\WINDOWS\system32\userinit.exe' bu regex ile ESLESMEZ ve
        # tamamen mesru varsayilan deger "Winlogon ele gecirilmis" gibi raporlanirdi.
        # Ordinal karsilastirma + ortamdan turetilen sistem yolu kullanilir.
        $userinitValue = ([string]$wl.Userinit).Trim().TrimEnd(',').Trim()
        $expectedUserinit = Join-Path $env:SystemRoot 'system32\userinit.exe'
        if ($wl.Userinit -and -not $userinitValue.Equals($expectedUserinit, [System.StringComparison]::OrdinalIgnoreCase)) {
            Add-KaanFinding -Technique 'Winlogon Userinit (T1547.004)' -Location 'HKLM:\...\Winlogon' -Name 'Userinit' -Value ([string]$wl.Userinit) -Risk 'high'
        }
        if ($wl.Shell -and $wl.Shell -notmatch '^explorer\.exe\s*$') {
            Add-KaanFinding -Technique 'Winlogon Shell (T1547.004)' -Location 'HKLM:\...\Winlogon' -Name 'Shell' -Value ([string]$wl.Shell) -Risk 'high'
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "Winlogon okunamadi: $($_.Exception.Message)"
    }

    # ---------- 5. Session Manager BootExecute / AppCertDlls ----------
    try {
        $sm = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction Stop
        $boot = @($sm.BootExecute) -join ' | '
        # Varsayilan deger yalnizca autocheck autochk * icerir.
        if ($boot -and $boot -notmatch '^autocheck autochk \*\s*$') {
            Add-KaanFinding -Technique 'BootExecute' -Location 'HKLM:\...\Session Manager' -Name 'BootExecute' -Value $boot -Risk 'high'
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "Session Manager okunamadi: $($_.Exception.Message)"
    }
    try {
        $acd = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\AppCertDlls'
        if (Test-Path -LiteralPath $acd) {
            $props = Get-ItemProperty -LiteralPath $acd -ErrorAction Stop
            foreach ($prop in $props.PSObject.Properties) {
                if ($prop.Name -like 'PS*') { continue }
                Add-KaanFinding -Technique 'AppCertDlls (T1546.009)' -Location $acd -Name $prop.Name -Value ([string]$prop.Value) -Risk 'high'
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "AppCertDlls okunamadi: $($_.Exception.Message)"
    }

    # ---------- 6. Netsh Helper DLL (T1546.007) ----------
    try {
        $netsh = 'HKLM:\SOFTWARE\Microsoft\NetSh'
        if (Test-Path -LiteralPath $netsh) {
            $props = Get-ItemProperty -LiteralPath $netsh -ErrorAction Stop
            foreach ($prop in $props.PSObject.Properties) {
                if ($prop.Name -like 'PS*') { continue }
                $value = [string]$prop.Value
                $risk = if ([regex]::IsMatch($value, '^[a-z0-9]+\.dll$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) { 'info' } else { 'review' }
                if ($risk -eq 'info' -and -not $IncludeLowSignal) { continue }
                Add-KaanFinding -Technique 'Netsh Helper DLL (T1546.007)' -Location $netsh -Name $prop.Name -Value $value -Risk $risk
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "NetSh okunamadi: $($_.Exception.Message)"
    }

    # ---------- 7. WMI olay aboneligi (T1546.003) ----------
    # Kalici WMI backdoor'lari __EventFilter + Consumer + Binding UCLUSUNDEN olusur; uclu Get-KaanWmiPersistence'ta
    # cozulur. Eskiden yalniz ada bakiliyordu: Windows'un kendi SCM baglamasinin Name'i bos oldugu icin 'Binding'
    # adiyla her yonetici taramasinda YUKSEK riskli arka kapi raporlaniyordu (olculdu). Tek basina bir filtre
    # hicbir sey calistiramaz, artik bulgu sayilmaz; baglanmamis calistirilabilir tuketiciler sayilir.
    foreach ($wmi in @(Get-KaanWmiPersistence -IncludeInfo:$IncludeLowSignal)) {
        $risk = if ($wmi.RiskLevel -eq 'Info') { 'info' } else { 'high' }
        $name = if ($wmi.Kind -eq 'Binding') { "$($wmi.Filter) -> $($wmi.Consumer)" } else { [string]$wmi.Consumer }
        $detail = @($wmi.Query, $wmi.Action | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }) -join ' | '
        Add-KaanFinding -Technique "WMI $($wmi.ConsumerClass) (T1546.003)" -Location 'root\subscription' -Name $name -Value $detail -Risk $risk
    }

    # ---------- 8. Baslangic klasorleri ----------
    foreach ($startup in @(
        [Environment]::GetFolderPath('Startup'),
        [Environment]::GetFolderPath('CommonStartup')
    )) {
        try {
            if ([string]::IsNullOrWhiteSpace($startup) -or -not (Test-Path -LiteralPath $startup)) { continue }
            Get-ChildItem -LiteralPath $startup -File -ErrorAction Stop |
                Where-Object { $_.Name -ne 'desktop.ini' } |
                ForEach-Object { Add-KaanFinding -Technique 'Startup Klasoru (T1547.001)' -Location $startup -Name $_.Name -Value $_.FullName -Risk 'review' }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "Startup klasoru okunamadi: $($_.Exception.Message)"
        }
    }

    # ---------- 9. PowerShell profilleri ----------
    foreach ($profilePath in @($PROFILE.AllUsersAllHosts, $PROFILE.CurrentUserAllHosts, $PROFILE.CurrentUserCurrentHost)) {
        try {
            if ($profilePath -and (Test-Path -LiteralPath $profilePath)) {
                $size = (Get-Item -LiteralPath $profilePath).Length
                Add-KaanFinding -Technique 'PowerShell Profili' -Location (Split-Path $profilePath -Parent) -Name (Split-Path $profilePath -Leaf) -Value "$size bayt" -Risk 'review'
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "Profil okunamadi: $($_.Exception.Message)"
        }
    }

    # ---------- 10. Zamanlanmis Gorevler (Logon / Oturum Tetikleyicileri) ----------
    try {
        if (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue) {
            $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue)
            foreach ($task in $tasks) {
                try {
                    $isLogon = $false
                    foreach ($tr in $task.Triggers) {
                        if ($null -eq $tr) { continue }
                        if ($tr.TriggerType -and $tr.TriggerType.ToString().Equals('Logon', [System.StringComparison]::OrdinalIgnoreCase)) {
                            $isLogon = $true; break
                        }
                        if ($tr.CimClass -and $tr.CimClass.CimClassName -eq 'MSFT_TaskLogonTrigger') {
                            $isLogon = $true; break
                        }
                    }
                    if ($isLogon) {
                        $actionText = ($task.Actions | ForEach-Object {
                            if ($_.Arguments) { "$($_.Execute) $($_.Arguments)" } else { "$($_.Execute)" }
                        }) -join '; '
                        $risk = if (Test-KaanTrustedPath -Value $actionText) { 'info' } else { 'review' }
                        if ($risk -eq 'info' -and -not $IncludeLowSignal) { continue }
                        Add-KaanFinding -Technique 'Zamanlanmis Gorev (Logon)' -Location $task.TaskPath -Name $task.TaskName -Value $actionText -Risk $risk
                    }
                } catch {
                    continue
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "Persistence" -Message "Zamanlanmis gorevler taranirken hata: $($_.Exception.Message)"
    }

    # ---------- Ozet ----------
    $high   = @($findings | Where-Object Risk -eq 'high').Count
    $review = @($findings | Where-Object Risk -eq 'review').Count

    if ($high -gt 0) {
        Write-KaanUiLog -Level "WARN" -Component "Persistence" -Message "$high YUKSEK sinyalli, $review incelenecek kalicilik girdisi bulundu."
    } elseif ($review -gt 0) {
        Write-KaanUiLog -Level "INFO" -Component "Persistence" -Message "Yuksek sinyalli bulgu yok; $review girdi manuel inceleme icin listelendi."
    } else {
        Write-KaanUiLog -Level "SUCCESS" -Component "Persistence" -Message "Kalicilik taramasi temiz: dikkat ceken girdi bulunamadi."
    }

    foreach ($finding in ($findings | Sort-Object @{Expression = { switch ($_.Risk) { 'high' { 0 } 'review' { 1 } default { 2 } } }})) {
        $level = if ($finding.Risk -eq 'high') { 'WARN' } else { 'INFO' }
        $shortValue = if ($finding.Value.Length -gt 120) { $finding.Value.Substring(0, 117) + '...' } else { $finding.Value }
        Write-KaanUiLog -Level $level -Component "Persistence" -Message ("[{0}] {1} -> {2} = {3}" -f $finding.Risk.ToUpperInvariant(), $finding.Technique, $finding.Name, $shortValue)
    }

    return $findings.ToArray()
}
