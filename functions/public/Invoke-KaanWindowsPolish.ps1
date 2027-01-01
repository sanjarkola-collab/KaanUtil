if ($PSScriptRoot -and [string]::Equals((Split-Path -Leaf $PSScriptRoot), 'public', [System.StringComparison]::OrdinalIgnoreCase)) {
    $plPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Invoke-KaanPolicyLedger.ps1'
    if (Test-Path -LiteralPath $plPath -PathType Leaf) { . $plPath }
}

function Set-KaanForegroundPriority {
    <#
    .SYNOPSIS
        Win32PrioritySeparation = 0x26 (kisa kuantum + degisken + on plan artisi 2).
    .NOTES
        Yaygin paylasilan 0x24 (36) degeri on plan artisini SIFIRLAR - yanlistir.
        Dogru deger 0x26 (38). Kaynak: Atlas win32-priority-separation.yml ve
        PC-Tuning docs/research.md bitmask tablosu (WinDbg ile dogrulanmis).
        Yeniden baslatma GEREKMEZ, aninda uygulanir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("Win32PrioritySeparation", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    $path = "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl"
    if ($Undo) {
        # Windows masaustu varsayilani 2 (0x02) - Windows bunu dinamik yonetir.
        return Restore-KaanPolicyBundle -BundleName "ForegroundPriority" -Component "Kernel" -DryRun:$DryRun `
            -Defaults @(@{ Path = $path; Name = "Win32PrioritySeparation"; Type = "DWord"; Value = 2 })
    }
    return Set-KaanPolicyBundle -BundleName "ForegroundPriority" -Component "Kernel" -DryRun:$DryRun `
        -Values @(@{ Path = $path; Name = "Win32PrioritySeparation"; Type = "DWord"; Value = 38 })
}

function Set-KaanMmcssResponsiveness {
    <#
    .SYNOPSIS
        MMCSS SystemResponsiveness = 10 (varsayilan 20).
    .NOTES
        Multimedya siniflandirma servisinin arka plan islere ayirdigi yuzdeyi
        dusurur. 10 BELGELENMIS araliktadir (Atlas config-mmcss.yml). Yaygin
        olarak paylasilan 0 degeri aralik disidir ve hicbir kaynakta olculmemistir
        - bu yuzden kullanilmiyor.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("SystemResponsiveness", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    $path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
    if ($Undo) {
        return Restore-KaanPolicyBundle -BundleName "MmcssResponsiveness" -Component "Latency" -DryRun:$DryRun `
            -Defaults @(@{ Path = $path; Name = "SystemResponsiveness"; Type = "DWord"; Value = 20 })
    }
    return Set-KaanPolicyBundle -BundleName "MmcssResponsiveness" -Component "Latency" -DryRun:$DryRun `
        -Values @(@{ Path = $path; Name = "SystemResponsiveness"; Type = "DWord"; Value = 10 })
}

function Set-KaanCopilotState {
    <#
    .SYNOPSIS
        Windows Copilot'u politika + gorev cubugu dugmesi duzeyinde kapatir.
    .NOTES
        TurnOffWindowsCopilot HEM HKLM HEM HKCU altina yazilmalidir; yalniz HKLM
        yetersiz raporlanmistir (privacy.sexy windows.yaml notu).
        Microsoft.Copilot Appx paketi AppX sekmesi (config/appx.json) tarafindan tek elden yonetilir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("WindowsCopilot", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    if (-not (Get-Command -Name 'Get-KaanAiPolicyCatalog' -ErrorAction SilentlyContinue)) {
        $catPath = if ($PSScriptRoot) { Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Get-KaanAiPolicyCatalog.ps1' } else { $null }
        if ($catPath -and (Test-Path -LiteralPath $catPath -PathType Leaf)) { . $catPath }
    }
    $values = @(Get-KaanAiPolicyCatalog -Section 'Copilot')

    if ($Undo) {
        # Without a backup the Windows default is the value being absent; writing 0 kept the
        # Copilot button hidden (ShowCopilotButton = 0 is the tweak's own value)
        $restored = Restore-KaanPolicyBundle -BundleName "Copilot" -Component "AiDebloat" -DryRun:$DryRun `
            -Defaults ($values | ForEach-Object { @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' } })
        Write-KaanUiLog -Level "INFO" -Component "AiDebloat" -Message "Copilot uygulamasi Microsoft Store'dan yeniden kurulabilir (ProductId 9NHT9RB2F4HD)."
        return $restored
    }

    $applied = Set-KaanPolicyBundle -BundleName "Copilot" -Component "AiDebloat" -Values $values -DryRun:$DryRun
    if ($applied) {
        Write-KaanUiLog -Level "INFO" -Component "AiDebloat" -Message "Copilot ilke ve gorev cubugu ayarlari uygulandi (Microsoft.Copilot Appx paketi AppX sekmesinden yonetilir)."
    }
    return $applied
}

function Set-KaanClickToDoState {
    <#
    .SYNOPSIS
        Windows Click to Do ozelligini kapatir (HKLM + HKCU).
    .NOTES
        Kaynak: Win11Debloat Disable_Click_to_Do.reg
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("ClickToDo", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    $values = @(
        @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "DisableClickToDo"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "DisableClickToDo"; Type = "DWord"; Value = 1 }
    )
    if ($Undo) {
        # Policy values: the Windows default is no policy at all
        return Restore-KaanPolicyBundle -BundleName "ClickToDo" -Component "AiDebloat" -DryRun:$DryRun `
            -Defaults ($values | ForEach-Object { @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' } })
    }
    return Set-KaanPolicyBundle -BundleName "ClickToDo" -Component "AiDebloat" -Values $values -DryRun:$DryRun
}

function Set-KaanAppAiFeatureState {
    <#
    .SYNOPSIS
        Paint, Notepad ve Edge icindeki yapay zeka ozelliklerini kapatir.
    .NOTES
        DIKKAT: Notepad politikasi 'HKLM\SOFTWARE\Policies\WindowsNotepad'
        altindadir - 'Policies\Microsoft\' alt anahtari YOKTUR.
        Edge'in GenAILocalFoundationalModelSettings degeri ters mantiklidir:
        1 = devre disi.
        Kaynak: Win11Debloat Disable_Paint/Notepad/Edge_AI_Features.reg
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("AppAiFeatures", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    if (-not (Get-Command -Name 'Get-KaanAiPolicyCatalog' -ErrorAction SilentlyContinue)) {
        $catPath = if ($PSScriptRoot) { Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Get-KaanAiPolicyCatalog.ps1' } else { $null }
        if ($catPath -and (Test-Path -LiteralPath $catPath -PathType Leaf)) { . $catPath }
    }
    $values = @(Get-KaanAiPolicyCatalog -Section 'AppAi')
    if ($Undo) {
        # Policy values: the Windows default is no policy at all. Writing 0 kept seven of the Edge
        # features switched off, since 0 is also the tweak's value for them.
        return Restore-KaanPolicyBundle -BundleName "AppAiFeatures" -Component "AiDebloat" -DryRun:$DryRun `
            -Defaults ($values | ForEach-Object { @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' } })
    }
    return Set-KaanPolicyBundle -BundleName "AppAiFeatures" -Component "AiDebloat" -Values $values -DryRun:$DryRun
}

function Set-KaanDeepAiFeatureState {
    <#
    .SYNOPSIS
        2026 Deep De-AI ilkelerini (Gaming Copilot, Settings Search AI, Photos/Snipping AI,
        Input Insights, AI Voice/Studio Effects) ve AI zamanlanmis gorevlerini geri alinabilir
        sekilde kapatir. (Kaynak: MIT zoicware/RemoveWindowsAI)
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("DeepAiFeatures", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    if (-not (Get-Command -Name 'Get-KaanAiPolicyCatalog' -ErrorAction SilentlyContinue)) {
        $catPath = if ($PSScriptRoot) { Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Get-KaanAiPolicyCatalog.ps1' } else { $null }
        if ($catPath -and (Test-Path -LiteralPath $catPath -PathType Leaf)) { . $catPath }
    }
    if (-not (Get-Command -Name 'Set-KaanStoreAiHubState' -ErrorAction SilentlyContinue)) {
        $hubPath = if ($PSScriptRoot) { Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Set-KaanStoreAiHubState.ps1' } else { $null }
        if ($hubPath -and (Test-Path -LiteralPath $hubPath -PathType Leaf)) { . $hubPath }
    }
    $values = @(@(Get-KaanAiPolicyCatalog -Section 'DeepAi') + @(Get-KaanAiPolicyCatalog -Section 'AppAi') + @(Get-KaanAiPolicyCatalog -Section 'ChromeAi'))
    $aiTaskPaths = @(Get-KaanAiScheduledTaskPaths)

    if ($Undo) {
        $regOk = Restore-KaanPolicyBundle -BundleName "DeepAiFeatures" -Component "AiDebloat" -DryRun:$isDryRun `
            -Defaults ($values | ForEach-Object { @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' } })
        $taskRestoreOk = $true
        if (-not $isDryRun -and (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue)) {
            $taskBak = Get-KaanTrustedBackupFile -Filter 'DeepAiTasks_*.json' -Component 'AiDebloat'
            if ($taskBak) {
                try {
                    $parsedTasks = Get-Content -LiteralPath $taskBak.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    $savedTasks = @($parsedTasks)
                    foreach ($st in $savedTasks) {
                        if ($st -and [string]$st.State -ne 'Disabled') {
                            $tObj = Get-ScheduledTask -TaskPath ([string]$st.TaskPath) -TaskName ([string]$st.TaskName) -ErrorAction SilentlyContinue
                            if ($null -ne $tObj) {
                                Enable-ScheduledTask -InputObject $tObj -ErrorAction Stop | Out-Null
                            }
                        }
                    }
                    if (Get-Command -Name 'Set-KaanBackupFileRestored' -ErrorAction SilentlyContinue) {
                        $null = Set-KaanBackupFileRestored -Path $taskBak.FullName -Component 'AiDebloat'
                    }
                } catch {
                    $taskRestoreOk = $false
                    Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "AI zamanlanmis gorev yedegi geri yuklenemedi: $($_.Exception.Message)"
                }
            }
        }
        $hubOk = $true
        if (Get-Command -Name 'Set-KaanStoreAiHubState' -ErrorAction SilentlyContinue) {
            try {
                $hubRes = Set-KaanStoreAiHubState -Undo -DryRun:$isDryRun
                if (Get-Command -Name 'Test-KaanActionFailed' -ErrorAction SilentlyContinue) {
                    if (Test-KaanActionFailed $hubRes) { $hubOk = $false }
                } elseif ($hubRes -is [bool] -and -not $hubRes) { $hubOk = $false }
            } catch {
                $hubOk = $false
                Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "Microsoft Store AI Hub geri yuklenemedi: $($_.Exception.Message)"
            }
        }
        return ([bool]$regOk -and $taskRestoreOk -and $hubOk)
    }

    $applied = Set-KaanPolicyBundle -BundleName "DeepAiFeatures" -Component "AiDebloat" -Values $values -DryRun:$isDryRun
    $tasksOk = $true
    $hubOk = $true
    if ($applied -and -not $isDryRun) {
        try {
            $foundTasks = New-Object System.Collections.Generic.List[object]
            foreach ($tp in $aiTaskPaths) {
                if ($tp.EndsWith('\*')) {
                    $dirPath = $tp.Substring(0, $tp.Length - 1)
                    foreach ($t in @(Get-ScheduledTask -TaskPath $dirPath -ErrorAction SilentlyContinue)) {
                        $foundTasks.Add($t)
                    }
                } else {
                    $splitIdx = $tp.LastIndexOf('\')
                    if ($splitIdx -ge 0) {
                        $dirPath = $tp.Substring(0, $splitIdx + 1)
                        $tName = $tp.Substring($splitIdx + 1)
                        foreach ($t in @(Get-ScheduledTask -TaskPath $dirPath -TaskName $tName -ErrorAction SilentlyContinue)) {
                            $foundTasks.Add($t)
                        }
                    }
                }
            }
            if ($foundTasks.Count -gt 0) {
                $existingTaskBak = if (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) {
                    Get-KaanTrustedBackupFile -Filter 'DeepAiTasks_*.json' -Component 'AiDebloat'
                } else { $null }
                if (Get-Command -Name 'Save-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) {
                    $snap = @($foundTasks | ForEach-Object { [pscustomobject]@{ TaskPath = [string]$_.TaskPath; TaskName = [string]$_.TaskName; State = [string]$_.State } })
                    if ($null -eq $existingTaskBak) {
                        $bakName = 'DeepAiTasks_{0}.json' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
                        $null = Save-KaanTrustedBackupFile -Name $bakName -Content (ConvertTo-Json -InputObject $snap -Depth 4) -Component 'AiDebloat'
                    } else {
                        $parsedSavedTasks = Get-Content -LiteralPath $existingTaskBak.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                        $savedTasks = @($parsedSavedTasks)
                        $seenKeys = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                        foreach ($sv in $savedTasks) { [void]$seenKeys.Add(([string]$sv.TaskPath) + ([string]$sv.TaskName)) }
                        $missingTasks = @($snap | Where-Object { -not $seenKeys.Contains(([string]$_.TaskPath) + ([string]$_.TaskName)) })
                        if ($missingTasks.Count -gt 0) {
                            $null = Save-KaanTrustedBackupFile -Name $existingTaskBak.Name -Content (ConvertTo-Json -InputObject @($savedTasks + $missingTasks) -Depth 4) -Replaces $existingTaskBak -Component 'AiDebloat'
                        }
                    }
                }
                $taskDisabled = 0
                $taskFailed = 0
                foreach ($t in $foundTasks) {
                    if ([string]$t.State -ne 'Disabled') {
                        try {
                            Disable-ScheduledTask -InputObject $t -ErrorAction Stop | Out-Null
                            $taskDisabled++
                        } catch {
                            $taskFailed++
                            Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "AI zamanlanmis gorev devre disi birakilamadi ($($t.TaskName)): $($_.Exception.Message)"
                        }
                    }
                }
                if ($taskFailed -gt 0) { $tasksOk = $false }
                Write-KaanUiLog -Level "INFO" -Component "AiDebloat" -Message "Deep De-AI: $taskDisabled/$($foundTasks.Count) AI zamanlanmis gorevi devre disi birakildi (hata: $taskFailed)."
            }
        } catch {
            $tasksOk = $false
            Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "AI zamanlanmis gorev taramasi kismen atlandi: $($_.Exception.Message)"
        }
    }
    if ($applied -and (Get-Command -Name 'Set-KaanStoreAiHubState' -ErrorAction SilentlyContinue)) {
        try {
            $hubRes = Set-KaanStoreAiHubState -DryRun:$isDryRun
            if ((Get-Command -Name 'Test-KaanActionFailed' -ErrorAction SilentlyContinue) -and (Test-KaanActionFailed $hubRes)) {
                $hubOk = $false
                Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "Microsoft Store AI Hub yamasi basarisiz oldu."
            } elseif ($hubRes -is [bool] -and -not $hubRes) {
                $hubOk = $false
                Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "Microsoft Store AI Hub yamasi basarisiz oldu."
            }
        } catch {
            $hubOk = $false
            Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "Microsoft Store AI Hub yamasi atlandi: $($_.Exception.Message)"
        }
    }
    return ([bool]$applied -and $tasksOk -and $hubOk)
}

function Set-KaanWindowsAdsState {
    <#
    .SYNOPSIS
        OFGB'nin temizledigi 14 reklam/oneri degerini ve Microsoft Store arama onerilerini (15 toplam) uygular.
    .NOTES
        DIKKAT - DisableSearchBoxSuggestions TERS MANTIKLIDIR: 1 = kapali.
        Diger tum degerlerde 0 = kapali.
        Kaynak: OFGB MainWindow.xaml.cs (13 kullanici + 1 yonetici degeri) + Win11Debloat #994
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$Undo, [switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("WindowsAds", $(if ($Undo) { "Geri al" } else { "Uygula" }))) {
        return $false
    }
    $cdm = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    $adv = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    $values = @(
        @{ Path = $adv; Name = "ShowSyncProviderNotifications"; Type = "DWord"; Value = 0 },
        @{ Path = $adv; Name = "Start_IrisRecommendations";     Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "RotatingLockScreenOverlayEnabled"; Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "SubscribedContent-338387Enabled";  Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "SubscribedContent-338393Enabled";  Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "SubscribedContent-353694Enabled";  Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "SubscribedContent-353696Enabled";  Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "SubscribedContent-338389Enabled";  Type = "DWord"; Value = 0 },
        @{ Path = $cdm; Name = "SubscribedContent-310093Enabled";  Type = "DWord"; Value = 0 },
        @{ Path = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\UserProfileEngagement"; Name = "ScoobeSystemSettingEnabled"; Type = "DWord"; Value = 0 },
        @{ Path = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.ActionCenter.SmartOptOut"; Name = "Enabled"; Type = "DWord"; Value = 0 },
        @{ Path = "HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer"; Name = "DisableSearchBoxSuggestions"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\SOFTWARE\Policies\Microsoft\Edge"; Name = "WebWidgetAllowed"; Type = "DWord"; Value = 0 },
        @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search"; Name = "DisableWebSearch"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings"; Name = "IsStoreSuggestionsEnabled"; Type = "DWord"; Value = 0 }
    )
    if ($Undo) {
        # Without a backup the Windows default is the value being absent; writing 1 forced
        # preferences such as BingSearchEnabled or AdvertisingInfo on a user who never had them set
        $defaults = $values | ForEach-Object { @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' } }
        return Restore-KaanPolicyBundle -BundleName "WindowsAds" -Component "Debloat" -Defaults $defaults -DryRun:$isDryRun
    }
    $result = Set-KaanPolicyBundle -BundleName "WindowsAds" -Component "Debloat" -Values $values -DryRun:$isDryRun
    if ($result -and -not $isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Debloat" -Message "Degisikliklerin tamaminin gorunmesi icin Explorer yeniden baslatilmali veya oturum kapatilip acilmali."
    }
    return $result
}

function Invoke-KaanWindowsPolish {
    <#
    .SYNOPSIS
        Windows arayuz, gecikme ve politika iyilestirmelerini topluca calistirir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$DryRun)

    # Set-KaanWindowsAdsState'in parametreleri YALNIZCA -Undo ve -DryRun'dir.
    # Onceki surum var olmayan -Disabled parametresini geciriyordu: cagri
    # ParameterBindingException firlatiyor, akis bir sonraki satirdan devam edip
    # kosulsuz $true donuyordu. Yani reklam temizligi HIC calismiyor ama fonksiyon
    # "basarili" raporluyordu. Uygulama yonu = -Undo VERILMEMESI demektir.
    $netSonucu = Set-KaanNetworkAdapterPolicy -Mode LowLatencyRss -DryRun:$DryRun
    $sonuclar = @(
        (Set-KaanForegroundPriority -DryRun:$DryRun),
        (Set-KaanMmcssResponsiveness -DryRun:$DryRun),
        $netSonucu,
        (Set-KaanWindowsAdsState -DryRun:$DryRun)
    )

    # Alt adimlarin sonucu artik yutulmuyor; biri basarisizsa fonksiyon da basarisiz.
    $basarisiz = if (Get-Command -Name 'Test-KaanActionFailed' -ErrorAction SilentlyContinue) {
        @($sonuclar | Where-Object { Test-KaanActionFailed -Result $_ }).Count
    } else {
        @($sonuclar | Where-Object { $_ -eq $false -or $null -eq $_ }).Count
    }
    if ($basarisiz -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Polish" -Message "Windows iyilestirme adimlarindan $basarisiz tanesi basarisiz oldu (24H2 varsayili degerler dokumante onaylandi)."
        return $false
    }
    return $true
}
