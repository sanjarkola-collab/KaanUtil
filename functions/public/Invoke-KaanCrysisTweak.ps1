# DeveloperPortListenerAudit ve TrimPolicyAudit fonksiyonlari
# functions/public/ altindaki kendi adanmis dosyalarina tasinmistir.


function Get-KaanWmiPersistenceAudit {
    <#
    .SYNOPSIS
        root/subscription altindaki kalici WMI filtre, tuketici ve baglarini salt okunur listeler.
    .NOTES
        Kalici bir WMI aboneligi tek basina zararli yazilim kaniti degildir.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "WmiAudit" -Message "[DryRun] root/subscription olay filtreleri, komut/script tuketicileri ve baglari salt okunur sorgulanacak."
        return [pscustomobject]@{
            Audit = "WmiPersistence"
            Mode = "DryRun"
            Success = $true
            Filters = @()
            CommandLineConsumers = @()
            ActiveScriptConsumers = @()
            Bindings = @()
            Errors = @()
        }
    }

    $namespace = "root\subscription"
    $errors = New-Object System.Collections.Generic.List[string]

    $filters = @()
    try {
        $filters = @(Get-CimInstance -Namespace $namespace -ClassName "__EventFilter" -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                Name = $_.Name
                QueryLanguage = $_.QueryLanguage
                QueryNamespace = $_.EventNamespace
                Query = $_.Query
            }
        })
    } catch {
        $errors.Add("WMI olay filtreleri okunamadi: $($_.Exception.Message)")
    }

    $commandConsumers = @()
    try {
        $commandConsumers = @(Get-CimInstance -Namespace $namespace -ClassName "CommandLineEventConsumer" -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                Name = $_.Name
                ExecutablePath = $_.ExecutablePath
                CommandLineTemplate = $_.CommandLineTemplate
                WorkingDirectory = $_.WorkingDirectory
            }
        })
    } catch {
        $errors.Add("WMI komut satiri tuketicileri okunamadi: $($_.Exception.Message)")
    }

    $scriptConsumers = @()
    try {
        $scriptConsumers = @(Get-CimInstance -Namespace $namespace -ClassName "ActiveScriptEventConsumer" -ErrorAction Stop | ForEach-Object {
            $scriptText = [string]$_.ScriptText
            $preview = if ($scriptText.Length -gt 240) { $scriptText.Substring(0, 240) + "..." } else { $scriptText }
            [pscustomobject]@{
                Name = $_.Name
                ScriptingEngine = $_.ScriptingEngine
                ScriptFileName = $_.ScriptFileName
                ScriptTextPreview = ($preview -replace '[\r\n]+', ' ')
            }
        })
    } catch {
        $errors.Add("WMI aktif betik tuketicileri okunamadi: $($_.Exception.Message)")
    }

    $bindings = @()
    try {
        $bindings = @(Get-CimInstance -Namespace $namespace -ClassName "__FilterToConsumerBinding" -ErrorAction Stop | ForEach-Object {
            [pscustomobject]@{
                Filter = [string]$_.Filter
                Consumer = [string]$_.Consumer
            }
        })
    } catch {
        $errors.Add("WMI filtre-tuketici baglari okunamadi: $($_.Exception.Message)")
    }

    $executionConsumerCount = $commandConsumers.Count + $scriptConsumers.Count
    $level = if ($executionConsumerCount -gt 0 -or $errors.Count -gt 0) { "WARN" } else { "INFO" }
    Write-KaanUiLog -Level $level -Component "WmiAudit" -Message "Filtre=$($filters.Count), komut tuketicisi=$($commandConsumers.Count), betik tuketicisi=$($scriptConsumers.Count), bag=$($bindings.Count). Bulgular tek basina zararli kaniti degildir."
    foreach ($consumer in $commandConsumers) {
        Write-KaanUiLog -Level "WARN" -Component "WmiAudit" -Message "Komut tuketicisi '$($consumer.Name)': $($consumer.ExecutablePath) $($consumer.CommandLineTemplate)"
    }
    foreach ($consumer in $scriptConsumers) {
        Write-KaanUiLog -Level "WARN" -Component "WmiAudit" -Message "Betik tuketicisi '$($consumer.Name)' ($($consumer.ScriptingEngine)): $($consumer.ScriptFileName) $($consumer.ScriptTextPreview)"
    }
    foreach ($auditError in $errors) {
        Write-KaanUiLog -Level "WARN" -Component "WmiAudit" -Message $auditError
    }

    return [pscustomobject]@{
        Audit = "WmiPersistence"
        Mode = "ReadOnly"
        Success = ($errors.Count -eq 0)
        CheckedAt = Get-Date
        Filters = @($filters)
        CommandLineConsumers = @($commandConsumers)
        ActiveScriptConsumers = @($scriptConsumers)
        Bindings = @($bindings)
        PotentialExecutionConsumerCount = $executionConsumerCount
        Errors = $errors.ToArray()
    }
}

function Get-KaanVbsHvciAudit {
    <#
    .SYNOPSIS
        Windows VBS ve HVCI yapilandirma/calisma durumunu salt okunur denetler.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "VbsHvciAudit" -Message "[DryRun] Win32_DeviceGuard ve HVCI ilke kaydi salt okunur sorgulanacak."
        return [pscustomobject]@{
            Audit = "VbsHvciStatus"
            Mode = "DryRun"
            Success = $true
            VbsStatusCode = $null
            VbsStatus = "Denetlenmedi"
            HvciConfigured = $null
            HvciRunning = $null
            Errors = @()
        }
    }

    $errors = New-Object System.Collections.Generic.List[string]
    $vbsStatusCode = $null
    $servicesConfigured = @()
    $servicesRunning = @()

    try {
        $deviceGuard = Get-CimInstance -Namespace "root\Microsoft\Windows\DeviceGuard" -ClassName "Win32_DeviceGuard" -ErrorAction Stop
        if ($deviceGuard) {
            $vbsStatusCode = [int]$deviceGuard.VirtualizationBasedSecurityStatus
            $servicesConfigured = @($deviceGuard.SecurityServicesConfigured | ForEach-Object { [int]$_ })
            $servicesRunning = @($deviceGuard.SecurityServicesRunning | ForEach-Object { [int]$_ })
        }
    } catch {
        $errors.Add("Win32_DeviceGuard durumu okunamadi: $($_.Exception.Message)")
    }

    $hvciRegistryEnabled = $null
    $hvciPolicyPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity"
    if (Test-Path -LiteralPath $hvciPolicyPath) {
        try {
            $hvciPolicy = Get-ItemProperty -LiteralPath $hvciPolicyPath -Name "Enabled" -ErrorAction Stop
            $hvciRegistryEnabled = ([int]$hvciPolicy.Enabled -eq 1)
        } catch {
            $errors.Add("HVCI ilke kaydi okunamadi: $($_.Exception.Message)")
        }
    } else {
        $hvciRegistryEnabled = $false
    }

    $vbsStatus = switch ($vbsStatusCode) {
        0 { "Etkin degil" }
        1 { "Etkin, ancak calismiyor" }
        2 { "Etkin ve calisiyor" }
        default { "Belirlenemedi" }
    }
    $hvciConfigured = if ($servicesConfigured.Count -gt 0) { $servicesConfigured -contains 2 } else { $hvciRegistryEnabled }
    $hvciRunning = if ($servicesRunning.Count -gt 0) { $servicesRunning -contains 2 } else { $null }

    $level = if ($errors.Count -gt 0 -or $vbsStatusCode -ne 2 -or $hvciRunning -ne $true) { "WARN" } else { "INFO" }
    Write-KaanUiLog -Level $level -Component "VbsHvciAudit" -Message "VBS=$vbsStatus; HVCI yapilandirilmis=$hvciConfigured; HVCI calisiyor=$hvciRunning. Bilinmeyen degerler destek/yetki farkindan kaynaklanabilir."
    foreach ($auditError in $errors) {
        Write-KaanUiLog -Level "WARN" -Component "VbsHvciAudit" -Message $auditError
    }

    return [pscustomobject]@{
        Audit = "VbsHvciStatus"
        Mode = "ReadOnly"
        Success = ($null -ne $vbsStatusCode)
        CheckedAt = Get-Date
        VbsStatusCode = $vbsStatusCode
        VbsStatus = $vbsStatus
        SecurityServicesConfigured = @($servicesConfigured)
        SecurityServicesRunning = @($servicesRunning)
        HvciRegistryEnabled = $hvciRegistryEnabled
        HvciConfigured = $hvciConfigured
        HvciRunning = $hvciRunning
        Errors = $errors.ToArray()
    }
}

function Invoke-KaanCrysisTweak {
    <#
    .SYNOPSIS
        CrysisTweaks onay kutularini dogru parametrelerle calistirir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$TweakKey,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    switch ($TweakKey) {
        "WPFTweaksLsaProtection" {
            if ($Undo) {
                $lsaResult = Restore-KaanEndpointState -IncludeLsa -DryRun:$isDryRun
                if ($lsaResult -is [bool] -and -not $lsaResult) { return $false }
            } else {
                if (-not $isDryRun) {
                    $saveResult = Save-KaanEndpointState -IncludeLsa
                    if ($saveResult -is [bool] -and -not $saveResult) { return $false }
                }
                # Deger 2 (UEFI kilidi OLMADAN etkin) - Invoke-KaanEndpointHardening ve
            # config/security.json ile AYNI deger. Deger 1 korumayi UEFI degiskenine
            # kilitler ve kayit defterinden geri alinamaz hale getirir.
            $runAsPplResult = Set-KaanRegistry -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPL" -Type "DWord" -Value 2 -DryRun:$isDryRun
                $runAsPplBootResult = Set-KaanRegistry -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPLBoot" -Type "DWord" -Value 2 -DryRun:$isDryRun
                if (($runAsPplResult -is [bool] -and -not $runAsPplResult) -or ($runAsPplBootResult -is [bool] -and -not $runAsPplBootResult)) { return $false }
            }
        }
        "WPFTweaksAsrTier1" {
            $tier1Keys = @(
                "BlockVulnerableSignedDrivers",
                "BlockLsassCredentialTheft",
                "BlockWmiPersistence",
                "BlockObfuscatedScripts",
                "BlockScriptDownloadedExe",
                "BlockAdvancedRansomware"
            )
            if ($Undo) { $hardeningResult = Undo-KaanEndpointHardening -AsrRuleKeys $tier1Keys -DryRun:$isDryRun }
            else { $hardeningResult = Invoke-KaanEndpointHardening -AsrRuleKeys $tier1Keys -DryRun:$isDryRun }
            if ($hardeningResult -is [bool] -and -not $hardeningResult) { return $false }
        }
        "WPFTweaksAsrTier2" {
            $tier2Keys = @(
                "BlockAdobeReaderChildProcesses",
                "BlockOfficeChildProcesses",
                "BlockOfficeMacroWin32Api",
                "BlockOfficeCodeInjection",
                "BlockOfficeExecutableContent",
                "BlockOfficeCommAppChildProcesses",
                "BlockEmailExecutableContent",
                "BlockUntrustedExecutableCriterion",
                "BlockPsExecWmiCommands",
                "BlockSafeModeReboot",
                "BlockUsbUnsignedProcesses",
                "BlockImpersonatedSystemTools",
                "BlockWebshellCreation"
            )
            if ($Undo) { $hardeningResult = Undo-KaanEndpointHardening -AsrRuleKeys $tier2Keys -DryRun:$isDryRun }
            else { $hardeningResult = Invoke-KaanEndpointHardening -AsrRuleKeys $tier2Keys -DryRun:$isDryRun }
            if ($hardeningResult -is [bool] -and -not $hardeningResult) { return $false }
        }
        "WPFTweaksClearDefenderExclusions" {
            if ($Undo) {
                Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Silinen Defender istisnalari otomatik olarak geri getirilemez."
                return $false
            } else {
                $hardeningResult = Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions -DryRun:$isDryRun
                if ($hardeningResult -eq $false) { return $false }
            }
        }
        "WPFTweaksInstallSysmon" {
            if ($Undo) { $sysmonResult = Uninstall-KaanSysmon -DryRun:$isDryRun }
            else { $sysmonResult = Install-KaanSysmon -RuleSet "Modular" -DryRun:$isDryRun }
            if ($sysmonResult -eq $false) { return $false }
        }
        "WPFTweaksHardenPSProfile" {
            if ($Undo) { $profileResult = Invoke-WinUtilUninstallPSProfile -DryRun:$isDryRun }
            else { $profileResult = Invoke-WinUtilInstallPSProfile -DryRun:$isDryRun }
            if ($profileResult -eq $false) { return $false }
        }
        "WPFTweaksEnableMsiMode" {
            if ($Undo) { $msiResult = Restore-KaanMsiMode -DryRun:$isDryRun }
            else { $msiResult = Enable-KaanMsiMode -Priority "High" -DryRun:$isDryRun }
            if ($msiResult -eq $false) { return $false }
        }
        "WPFTweaksDisableCpuParking" {
            if ($Undo) { $cpuResult = Restore-KaanCpuParking -DryRun:$isDryRun }
            else { $cpuResult = Disable-KaanCpuParking -DryRun:$isDryRun }
            if ($cpuResult -eq $false) { return $false }
        }
        "WPFTweaksOptimizeTimerBcd" {
            if ($Undo) { $timerResult = Restore-KaanTimerResolutionBcd -DryRun:$isDryRun }
            else { $timerResult = Set-KaanTimerResolutionBcd -OptimizeBcd:$true -DryRun:$isDryRun }
            if ($timerResult -eq $false) { return $false }
        }
        "WPFTweaksAiRecallDebloat" {
            if ($Undo) { $aiResult = Undo-KaanAiDebloat -DryRun:$isDryRun }
            else { $aiResult = Invoke-KaanAiDebloat -DryRun:$isDryRun }
            if ($aiResult -eq $false) { return $false }
        }
        "WPFTweaksGoodbyeDpi" {
            if ($Undo) { $dpiResult = Remove-KaanGoodbyeDpi -DryRun:$isDryRun }
            # "Balanced" ValidateSet'te YOK; bu tweak her calistirildiginda istisna firlatiyordu.
            else { $dpiResult = Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun }
            if ($dpiResult -eq $false) { return $false }
        }
        "WPFTweaksNextDnsStrict" {
            if ($Undo) {
                $dnsResult = Restore-KaanDnsState -DryRun:$isDryRun
                if ($dnsResult -eq $false) { return $false }
            } else {
                $dnsResult = Set-KaanNextDnsDoH -DoHPolicy 3 -AllowFallbackToUdp $false -StrictNoLeak -DryRun:$isDryRun
                if ($dnsResult -eq $false) { return $false }
            }
        }
        "WPFTweaksDisableNicPowerSaving" {
            $networkResult = Set-KaanNetworkAdapterPolicy -Mode "PowerSaving" -Undo:$Undo -DryRun:$isDryRun
            if ($networkResult -is [bool] -and -not $networkResult) { return $false }
        }
        "WPFTweaksEnableLowLatencyNic" {
            $networkResult = Set-KaanNetworkAdapterPolicy -Mode "LowLatencyRss" -Undo:$Undo -DryRun:$isDryRun
            if ($networkResult -is [bool] -and -not $networkResult) { return $false }
        }
        "WPFTweaksEnableGameMode" {
            $gameModeValue = if ($Undo) { 0 } else { 1 }
            foreach ($valueName in @("AllowAutoGameMode", "AutoGameModeEnabled")) {
                $gameModeResult = Set-KaanRegistry -Path "HKCU:\Software\Microsoft\GameBar" -Name $valueName -Type "DWord" -Value $gameModeValue -DryRun:$isDryRun
                if ($gameModeResult -is [bool] -and -not $gameModeResult) { return $false }
            }

            # GameDVR KAPATMA - onceki surumde EKSIKTI.
            # crysistweaks.json'daki Description bu iki degeri ADIYLA vaat ediyor:
            #   "GameDVR arka plan kaydini kapatir
            #    (AppCaptureEnabled=0 ve GameDVR_Enabled=0 birlikte gerekir)"
            # Isleyici ise yalnizca GameBar Oyun Modu anahtarlarini yaziyordu;
            # ikisine de DOKUNMUYORDU. Kullanici arka plan kaydinin kapandigini
            # sanip oynamaya devam ediyor, DVR calismaya ve FPS yemeye devam
            # ediyordu. Bu, docs/PLACEBO.md'nin yasakladigi "yapmadigi seyi
            # bildirme" sinifidir.
            # Iki anahtarin BIRLIKTE gerektigi notu PC-Tuning README'sinden gelir:
            # yalnizca birini yazmak DVR'i tam kapatmaz.
            $dvrValue = if ($Undo) { 1 } else { 0 }
            $dvrTargets = @(
                @{ Path = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR"; Name = "AppCaptureEnabled" },
                @{ Path = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR"; Name = "AudioCaptureEnabled" },
                @{ Path = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR"; Name = "CursorCaptureEnabled" },
                @{ Path = "HKCU:\System\GameConfigStore";                            Name = "GameDVR_Enabled"   }
            )
            foreach ($dvr in $dvrTargets) {
                $dvrResult = Set-KaanRegistry -Path $dvr.Path -Name $dvr.Name -Type "DWord" -Value $dvrValue -DryRun:$isDryRun
                if ($dvrResult -is [bool] -and -not $dvrResult) { return $false }
            }
        }
        "WPFTweaksCanaryDecoys" {
            if ($Undo) {
                $decoyPath = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)) ".kaan_canary_vault"
                if ($isDryRun) { Write-KaanUiLog -Level "INFO" -Component "Canary" -Message "[DryRun] Canary dizini kaldirilacak: $decoyPath" }
                elseif (Test-Path -LiteralPath $decoyPath -PathType Container) { Remove-Item -LiteralPath $decoyPath -Recurse -Force }
            } else {
                $canaryResult = Install-KaanCanaryDecoys -DryRun:$isDryRun
                if ($canaryResult -eq $false) { return $false }
            }
        }
        "WPFTweaksDevPortsPreserve" {
            if ($Undo) { Write-KaanUiLog -Level "INFO" -Component "DevPortAudit" -Message "Salt okunur dinleyici denetimi geri alma gerektirmez." }
            else {
                $auditResult = Get-KaanDeveloperPortListenerAudit -DryRun:$isDryRun
                if ($null -eq $auditResult -or $auditResult.Success -eq $false) { return $false }
            }
        }
        "WPFTweaksTrimAudit" {
            if ($Undo) { Write-KaanUiLog -Level "INFO" -Component "TrimAudit" -Message "Salt okunur TRIM politika denetimi geri alma gerektirmez." }
            else {
                $auditResult = Get-KaanTrimPolicyAudit -DryRun:$isDryRun
                if ($null -eq $auditResult -or $auditResult.Success -eq $false) { return $false }
            }
        }
        "WPFTweaksWmiAudit" {
            if ($Undo) { Write-KaanUiLog -Level "INFO" -Component "WmiAudit" -Message "Salt okunur WMI abonelik denetimi geri alma gerektirmez." }
            else {
                $auditResult = Get-KaanWmiPersistenceAudit -DryRun:$isDryRun
                if ($null -eq $auditResult -or $auditResult.Success -eq $false) { return $false }
            }
        }
        "WPFTweaksVbsHvciAudit" {
            if ($Undo) { Write-KaanUiLog -Level "INFO" -Component "VbsHvciAudit" -Message "Salt okunur VBS/HVCI durum denetimi geri alma gerektirmez." }
            else {
                $auditResult = Get-KaanVbsHvciAudit -DryRun:$isDryRun
                if ($null -eq $auditResult -or $auditResult.Success -eq $false) { return $false }
            }
        }
        "WPFTweaksWin32PrioritySeparation" {
            if (-not (Set-KaanForegroundPriority -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksMmcssResponsiveness" {
            if (-not (Set-KaanMmcssResponsiveness -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksCopilotRemove" {
            if (-not (Set-KaanCopilotState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksClickToDo" {
            if (-not (Set-KaanClickToDoState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksAppAiFeatures" {
            if (-not (Set-KaanAppAiFeatureState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksOfgbAds" {
            if (-not (Set-KaanWindowsAdsState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksStevenBlackHosts" {
            if (-not (Install-KaanHostsShield -Variant "Base" -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksClassicContextMenu" {
            if ($Undo) {
                if (-not (Undo-KaanContextMenuTools -DryRun:$isDryRun)) { return $false }
            } else {
                if (-not (Set-KaanContextMenuTools -DryRun:$isDryRun)) { return $false }
            }
        }
        default {
            if (Test-KaanDeclarativeTweak -TweakKey $TweakKey) {
                return (Invoke-KaanDeclarativeTweak -TweakKey $TweakKey -Undo:$Undo -DryRun:$isDryRun)
            }
            return $false
        }
    }

    return $true
}
