function New-KaanSystemSnapshot {
    <#
    .SYNOPSIS
        Mevcut sistem yapilandirma durumunu kapsamli bir JSON snapshot dosyasina kaydeder.
    .DESCRIPTION
        Deterministik geri yukleme (rollback) icin tam sistem yapilandirmasini yakalar:
        - Registry anahtarlari (Win32PrioritySeparation, MMCSS, Nagle, NetworkThrottling vb.)
        - BCD ayarlari (useplatformclock, disabledynamictick, tscsyncpolicy)
        - Ag adaptoru gelismis ozellikleri (RSS, RSC, EEE, Interrupt Moderation, Flow Control)
        - Servis durumlari (SysMain, DiagTrack, WSearch, dmwappushservice, CDPUserSvc)
        - Aktif guc plani GUID ve adi
        - VBS/HVCI durumu (VirtualizationBasedSecurityStatus)
        - KaanQoS-* QoS politikalari
        SHA-256 checksum ile kurcalanma tespiti saglar.
    .PARAMETER OutputPath
        Ozel JSON cikti dosya yolu. Varsayilan: $env:ProgramData\KaanToolbox\Snapshots\Snapshot_YYYYMMDD_HHmmss.json
    .PARAMETER DryRun
        Snapshot almaz, sadece toplanacak verileri konsola yazar.
    .OUTPUTS
        [PSCustomObject] Success, Path, Sha256 ve Snapshot verileri.
    .EXAMPLE
        New-KaanSystemSnapshot
        New-KaanSystemSnapshot -OutputPath "C:\Backup\MySnapshot.json"
        New-KaanSystemSnapshot -DryRun
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Position = 0)]
        [string]$OutputPath,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # =========================================================================
    #  Cikti yolu belirleme
    # =========================================================================
    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $snapshotDir = Join-Path $env:ProgramData 'KaanToolbox\Snapshots'
        # DryRun writes nothing, not even the directory
        if (-not $isDryRun -and -not (Test-Path -LiteralPath $snapshotDir)) {
            New-Item -ItemType Directory -Path $snapshotDir -Force | Out-Null
        }
        $OutputPath = Join-Path $snapshotDir "Snapshot_$stamp.json"
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "Kapsamli sistem yapilandirma snapshot'i aliniyor..."

    # =========================================================================
    #  1. REGISTRY ANAHTARLARI
    # =========================================================================
    function Read-KaanRegValue {
        param([string]$Path, [string]$Name)
        # A value that does not exist is recorded as '__ABSENT__', so the restore can remove one a
        # tweak created later (Nagle values are absent by default). $null still means "could
        # not be read" and the restore leaves it alone.
        try {
            if (-not (Test-Path -LiteralPath $Path)) { return '__ABSENT__' }
            $property = (Get-ItemProperty -LiteralPath $Path -ErrorAction Stop).PSObject.Properties[$Name]
            if ($null -eq $property) { return '__ABSENT__' }
            return $property.Value
        } catch {
            return $null
        }
    }

    $registryKeys = [ordered]@{
        # Islemci onceliklendirme (foreground vs background)
        Win32PrioritySeparation = (Read-KaanRegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl' -Name 'Win32PrioritySeparation')

        # MMCSS Sistem Duyarliligi
        MMCSS_SystemResponsiveness = (Read-KaanRegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' -Name 'SystemResponsiveness')

        # MMCSS Oyun zamanlamasi
        MMCSS_Games_GpuPriority = (Read-KaanRegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' -Name 'GPU Priority')
        MMCSS_Games_Priority = (Read-KaanRegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' -Name 'Priority')
        MMCSS_Games_SchedulingCategory = (Read-KaanRegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' -Name 'Scheduling Category')
        MMCSS_Games_SFIOPriority = (Read-KaanRegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games' -Name 'SFIO Priority')

        # Ag kisitlama indeksi
        NetworkThrottlingIndex = (Read-KaanRegValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' -Name 'NetworkThrottlingIndex')

        # Nagle algoritmasi - tum arayuzlerde ara
        NagleInterfaces = @(try {
            $ifRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
            if (Test-Path -LiteralPath $ifRoot) {
                Get-ChildItem -LiteralPath $ifRoot -ErrorAction SilentlyContinue | ForEach-Object {
                    $guid = $_.PSChildName
                    $tcpAckFreq = (Read-KaanRegValue -Path $_.PSPath -Name 'TcpAckFrequency')
                    $tcpNoDelay = (Read-KaanRegValue -Path $_.PSPath -Name 'TCPNoDelay')
                    if ($null -ne $tcpAckFreq -or $null -ne $tcpNoDelay) {
                        [ordered]@{
                            InterfaceGuid   = $guid
                            TcpAckFrequency = $tcpAckFreq
                            TCPNoDelay      = $tcpNoDelay
                        }
                    }
                }
            }
        } catch {
            # Warning stream, not output: this sits inside the array the snapshot keeps. Without
            # these entries a later restore cannot put Nagle back, so it must not pass silently.
            Write-Warning "Nagle arayuz degerleri anlik goruntuye alinamadi; geri yukleme bunlari geri getiremez: $($_.Exception.Message)"
        })

        # DisablePagingExecutive - cekirdek bellek sayfalanmasi
        DisablePagingExecutive = (Read-KaanRegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name 'DisablePagingExecutive')

        # LargeSystemCache
        LargeSystemCache = (Read-KaanRegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management' -Name 'LargeSystemCache')
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "Registry anahtarlari okundu."

    # =========================================================================
    #  2. BCD AYARLARI
    # =========================================================================
    $bcdSettings = [ordered]@{
        BcdReadable       = $false
        UseplatformClock   = $null
        DisableDynamicTick = $null
        TscSyncPolicy      = $null
    }

    try {
        $bcdExe = Join-Path $env:SystemRoot 'System32\bcdedit.exe'
        $bcdOut = & $bcdExe '/enum' 'ACTIVE' 2>&1
        if ($LASTEXITCODE -eq 0) {
            $bcdRaw = @($bcdOut) -join "`n"
            $bcdSettings.BcdReadable = $true

            # BCD degerlerini ayristir
            function Get-KaanBcdField {
                param([string]$Raw, [string]$FieldName)
                if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }
                $line = @($Raw -split "`n" | Where-Object { $_ -match ('^\s*' + [regex]::Escape($FieldName) + '\s') }) | Select-Object -First 1
                if ($null -eq $line) { return '' }  # okundu ama ayar YOK = gercekten kapali
                return $line.Trim()
            }

            $bcdSettings.UseplatformClock   = (Get-KaanBcdField -Raw $bcdRaw -FieldName 'useplatformclock')
            $bcdSettings.DisableDynamicTick = (Get-KaanBcdField -Raw $bcdRaw -FieldName 'disabledynamictick')
            $bcdSettings.TscSyncPolicy      = (Get-KaanBcdField -Raw $bcdRaw -FieldName 'tscsyncpolicy')
        } else {
            Write-KaanUiLog -Level "WARN" -Component "SystemSnapshot" -Message "BCD okunamadi (cikis $LASTEXITCODE); yonetici hakki gerekir."
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "SystemSnapshot" -Message "BCD okuma hatasi: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "BCD ayarlari okundu (Okunabilir: $($bcdSettings.BcdReadable))."

    # =========================================================================
    #  3. AG ADAPTORU GELISMIS OZELLIKLERI
    # =========================================================================
    $networkAdapterProps = @()
    try {
        $targetProps = @('*RSS*', '*RSC*', '*EEE*', '*Energy Efficient*', '*Interrupt Moderation*', '*Flow Control*')
        $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
        foreach ($adapter in $adapters) {
            $advProps = @()
            foreach ($pattern in $targetProps) {
                $found = Get-NetAdapterAdvancedProperty -Name $adapter.Name -DisplayName $pattern -ErrorAction SilentlyContinue
                if ($found) {
                    foreach ($prop in $found) {
                        $advProps += [ordered]@{
                            DisplayName  = $prop.DisplayName
                            RegistryKeyword = $prop.RegistryKeyword
                            DisplayValue = $prop.DisplayValue
                            RegistryValue = $prop.RegistryValue
                        }
                    }
                }
            }
            if ($advProps.Count -gt 0) {
                $networkAdapterProps += [ordered]@{
                    AdapterName        = $adapter.Name
                    InterfaceDescription = $adapter.InterfaceDescription
                    MacAddress         = $adapter.MacAddress
                    Properties         = $advProps
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "SystemSnapshot" -Message "Ag adaptoru ozellikleri okunamadi: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "Ag adaptoru ozellikleri okundu ($($networkAdapterProps.Count) adaptor)."

    # =========================================================================
    #  4. SERVIS DURUMLARI
    # =========================================================================
    $targetServices = @('SysMain', 'DiagTrack', 'WSearch', 'dmwappushservice', 'CDPUserSvc')
    $serviceStates = [ordered]@{}
    foreach ($svcName in $targetServices) {
        try {
            $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
            if ($svc) {
                $startType = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName" -Name 'Start' -ErrorAction SilentlyContinue).Start
                $serviceStates[$svcName] = [ordered]@{
                    Status    = $svc.Status.ToString()
                    StartType = $startType
                    DisplayName = $svc.DisplayName
                }
            } else {
                $serviceStates[$svcName] = $null
            }
        } catch {
            $serviceStates[$svcName] = $null
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "Servis durumlari okundu."

    # =========================================================================
    #  5. GUC PLANI
    # =========================================================================
    $powerPlan = [ordered]@{
        ActiveGuid = $null
        ActiveName = $null
        RawOutput  = $null
    }
    try {
        $pwrRaw = & (Join-Path $env:SystemRoot 'System32\powercfg.exe') '/getactivescheme' 2>&1
        if ($LASTEXITCODE -eq 0) {
            $pwrLine = ($pwrRaw | Out-String).Trim()
            $powerPlan.RawOutput = $pwrLine
            if ($pwrLine -match ':\s*([0-9a-fA-F\-]{36})') {
                $powerPlan.ActiveGuid = $Matches[1]
            }
            if ($pwrLine -match '\(([^)]+)\)') {
                $powerPlan.ActiveName = $Matches[1]
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "SystemSnapshot" -Message "Guc plani okunamadi: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "Guc plani okundu: $($powerPlan.ActiveName)"

    # =========================================================================
    #  6. VBS / HVCI DURUMU
    # =========================================================================
    $vbsState = [ordered]@{
        VirtualizationBasedSecurityStatus = $null
        CodeIntegrityPolicyEnforcementStatus = $null
        Available = $false
    }
    try {
        $devGuard = Get-KaanCachedCimInstance -ClassName 'Win32_DeviceGuard' -Namespace 'root\Microsoft\Windows\DeviceGuard' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($devGuard) {
            $vbsState.VirtualizationBasedSecurityStatus = $devGuard.VirtualizationBasedSecurityStatus
            $vbsState.CodeIntegrityPolicyEnforcementStatus = $devGuard.CodeIntegrityPolicyEnforcementStatus
            $vbsState.Available = $true
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "SystemSnapshot" -Message "VBS/HVCI durumu okunamadi: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "VBS/HVCI durumu okundu."

    # =========================================================================
    #  7. QoS POLITIKALARI (KaanQoS-*)
    # =========================================================================
    $qosPolicies = @()
    try {
        # An empty list makes the restore remove every KaanQoS-* policy, so a failed read must
        # not look like "none": it is recorded as $null and the restore leaves QoS alone
        $policies = Get-NetQosPolicy -ErrorAction Stop | Where-Object { $_.Name -like 'KaanQoS-*' }
        foreach ($pol in $policies) {
            $qosPolicies += [ordered]@{
                Name               = $pol.Name
                Owner              = $pol.Owner
                DSCPValue          = $pol.DSCPValue
                AppPathNameMatchCondition = $pol.AppPathNameMatchCondition
                IPProtocolMatchCondition  = $pol.IPProtocolMatchCondition
                NetworkProfile     = $pol.NetworkProfile
            }
        }
    } catch {
        $qosPolicies = $null
        Write-KaanUiLog -Level "WARN" -Component "SystemSnapshot" -Message "QoS politikalari okunamadi: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "QoS politikalari okundu ($($qosPolicies.Count) adet)."

    # =========================================================================
    #  METADATA
    # =========================================================================
    # Surum, Compile.ps1'in start.ps1'e yazdigi $sync.version'dir. Onceki KaanUtil.psd1 aramasi
    # hic var olmayan bir dosyayi ariyordu ve runspace'te bos $PSScriptRoot ile hata veriyordu.
    $kaanVersion = 'unknown'
    if ($null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.version) -and -not ([string]$sync.version).StartsWith("#", [StringComparison]::Ordinal)) {
        $kaanVersion = [string]$sync.version
    }

    # =========================================================================
    #  STATE VERISI BIRLESTIR
    # =========================================================================
    $stateData = [ordered]@{
        TimestampUtc       = [DateTime]::UtcNow.ToString("o")
        ComputerName       = $env:COMPUTERNAME
        OsVersion          = [Environment]::OSVersion.VersionString
        OsBuild            = $(
            try {
                $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
                if ($cv -and $cv.CurrentBuildNumber) { [int]$cv.CurrentBuildNumber } else { (Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction SilentlyContinue | Select-Object -First 1).BuildNumber }
            } catch {
                (Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction SilentlyContinue | Select-Object -First 1).BuildNumber
            }
        )
        KaanUtilVersion    = $kaanVersion
        RegistryKeys       = $registryKeys
        BcdSettings        = $bcdSettings
        NetworkAdapterProps = $networkAdapterProps
        ServiceStates      = $serviceStates
        PowerPlan          = $powerPlan
        VbsHvciState       = $vbsState
        QosPolicies        = $qosPolicies
    }

    # =========================================================================
    #  DRY RUN KONTROLU
    # =========================================================================
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "[DryRun] Toplanacak veriler:"
        $stateData | ConvertTo-Json -Depth 8 | Write-Host -ForegroundColor DarkGray
        Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "[DryRun] Snapshot dosyaya yazilmayacak: $OutputPath"
        return [PSCustomObject]@{
            Success  = $true
            Path     = $OutputPath
            Sha256   = 'DryRun'
            Snapshot = $stateData
        }
    }

    # =========================================================================
    #  SHA-256 CHECKSUM VE DOSYA YAZIMI
    # =========================================================================
    try {
        # The hash covers StateJson, so a snapshot from either PowerShell edition restores in the other
        $document = New-KaanSnapshotDocument -State $stateData -Format "KaanUtil-SystemSnapshot-v4" -Depth 8 -HeaderInfo ([ordered]@{
                CreatedAtUtc = $stateData.TimestampUtc
                ComputerName = $stateData.ComputerName
            })
        $sha256Hex = $document.Sha256
        $finalPayload = $document.Payload
        $finalJson = $document.Text

        # Dizin yoksa olustur
        $parentDir = Split-Path -Path $OutputPath -Parent
        if (-not (Test-Path -LiteralPath $parentDir)) {
            New-Item -ItemType Directory -Path $parentDir -Force | Out-Null
        }

        [System.IO.File]::WriteAllText($OutputPath, $finalJson, [System.Text.UTF8Encoding]::new($true))

        Write-KaanUiLog -Level "SUCCESS" -Component "SystemSnapshot" -Message "Kapsamli sistem snapshot kaydedildi (SHA-256: $sha256Hex)"
        Write-KaanUiLog -Level "INFO" -Component "SystemSnapshot" -Message "Dosya: $OutputPath"

        return [PSCustomObject]@{
            Success  = $true
            Path     = $OutputPath
            Sha256   = $sha256Hex
            Snapshot = $finalPayload
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "SystemSnapshot" -Message "Snapshot kayit hatasi: $($_.Exception.Message)"
        return [PSCustomObject]@{
            Success  = $false
            Path     = $OutputPath
            Sha256   = $null
            Snapshot = $null
        }
    }
}
