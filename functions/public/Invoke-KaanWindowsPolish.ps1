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
    $values = @(Get-KaanAiPolicyCatalog -Section 'DeepAi')
    $aiTaskPaths = @(Get-KaanAiScheduledTaskPaths)

    if ($Undo) {
        $regOk = Restore-KaanPolicyBundle -BundleName "DeepAiFeatures" -Component "AiDebloat" -DryRun:$DryRun `
            -Defaults ($values | ForEach-Object { @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' } })
        if (-not $isDryRun -and (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue)) {
            $taskBak = Get-KaanTrustedBackupFile -Filter 'DeepAiTasks_*.json' -Component 'AiDebloat'
            if ($taskBak) {
                try {
                    $savedTasks = @(Get-Content -LiteralPath $taskBak.FullName -Raw -Encoding UTF8 | ConvertFrom-Json)
                    foreach ($st in $savedTasks) {
                        if ($st -and [string]$st.State -ne 'Disabled') {
                            Get-ScheduledTask -TaskPath ([string]$st.TaskPath) -TaskName ([string]$st.TaskName) -ErrorAction SilentlyContinue |
                                Enable-ScheduledTask -ErrorAction SilentlyContinue | Out-Null
                        }
                    }
                    if (Get-Command -Name 'Set-KaanBackupFileRestored' -ErrorAction SilentlyContinue) {
                        $null = Set-KaanBackupFileRestored -Path $taskBak.FullName -Component 'AiDebloat'
                    }
                } catch {
                    Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "AI zamanlanmis gorev yedegi geri yuklenemedi: $($_.Exception.Message)"
                }
            }
        }
        if (Get-Command -Name 'Set-KaanStoreAiHubState' -ErrorAction SilentlyContinue) {
            try {
                $null = Set-KaanStoreAiHubState -Undo -DryRun:$DryRun
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "Microsoft Store AI Hub geri yuklenemedi: $($_.Exception.Message)"
            }
        }
        return $regOk
    }

    $applied = Set-KaanPolicyBundle -BundleName "DeepAiFeatures" -Component "AiDebloat" -Values $values -DryRun:$DryRun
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
                if ($null -eq $existingTaskBak -and (Get-Command -Name 'Save-KaanTrustedBackupFile' -ErrorAction SilentlyContinue)) {
                    $snap = @($foundTasks | ForEach-Object { [pscustomobject]@{ TaskPath = [string]$_.TaskPath; TaskName = [string]$_.TaskName; State = [string]$_.State } })
                    $bakName = 'DeepAiTasks_{0}.json' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
                    $null = Save-KaanTrustedBackupFile -Name $bakName -Content (ConvertTo-Json -InputObject $snap -Depth 4) -Component 'AiDebloat'
                }
                foreach ($t in $foundTasks) {
                    if ([string]$t.State -ne 'Disabled') {
                        Disable-ScheduledTask -InputObject $t -ErrorAction SilentlyContinue | Out-Null
                    }
                }
                Write-KaanUiLog -Level "INFO" -Component "AiDebloat" -Message "Deep De-AI: $($foundTasks.Count) AI zamanlanmis gorevi yedeklenerek devre disi birakildi."
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "AI zamanlanmis gorev taramasi kismen atlandi: $($_.Exception.Message)"
        }
    }
    if ($applied -and (Get-Command -Name 'Set-KaanStoreAiHubState' -ErrorAction SilentlyContinue)) {
        try {
            $null = Set-KaanStoreAiHubState -DryRun:$DryRun
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "AiDebloat" -Message "Microsoft Store AI Hub yamasi atlandi: $($_.Exception.Message)"
        }
    }
    return $applied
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
        return Restore-KaanPolicyBundle -BundleName "WindowsAds" -Component "Debloat" -Defaults $defaults -DryRun:$DryRun
    }
    $result = Set-KaanPolicyBundle -BundleName "WindowsAds" -Component "Debloat" -Values $values -DryRun:$DryRun
    if ($result) {
        Write-KaanUiLog -Level "INFO" -Component "Debloat" -Message "Degisikliklerin tamaminin gorunmesi icin Explorer yeniden baslatilmali veya oturum kapatilip acilmali."
    }
    return $result
}

function Install-KaanHostsShield {
    <#
    .SYNOPSIS
        StevenBlack birlesik listesini hosts dosyasina isaretli blok halinde yazar.
    .DESCRIPTION
        Mevcut hosts dosyasi ONCE yedeklenir. Icerik
        '# === KAANUTIL HOSTS SHIELD BASLANGIC ===' ve '... BITIS ===' sinirlari
        arasina yazilir; boylece geri alma kullanicinin kendi girdilerine
        DOKUNMADAN yalniz bu blogu siler.

        Kaynak sirasi: guncel liste agdan indirilir; olmazsa (veya cevrimdisi kipte hic denenmeden)
        assets\offline\stevenblack-hosts.zip icindeki dogrulanmis '<Variant>/hosts', o da yoksa yerel
        depo hub'indaki StevenBlack/hosts klonu kullanilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [ValidateSet("Base", "FakeNews", "Gambling", "Porn", "Social", "Full")]
        [string]$Variant = "Base",
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $hostsPath = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"
    $beginMark = "# === KAANUTIL HOSTS SHIELD BASLANGIC ==="
    $endMark   = "# === KAANUTIL HOSTS SHIELD BITIS ==="

    # ---------- Geri alma ----------
    if ($Undo) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Hosts" -Message "[DryRun] hosts dosyasindaki KaanUtil blogu kaldirilacak."
            return $true
        }
        try {
            if (-not (Test-Path -LiteralPath $hostsPath)) { return $true }
            $content = Get-Content -LiteralPath $hostsPath -Raw -Encoding UTF8
            if ($content -notmatch [regex]::Escape($beginMark)) {
                Write-KaanUiLog -Level "INFO" -Component "Hosts" -Message "KaanUtil hosts blogu bulunamadi; degisiklik yok."
                return $true
            }
            $pattern = '(?s)\r?\n?' + [regex]::Escape($beginMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
            $cleaned = [regex]::Replace($content, $pattern, "`r`n")
            [IO.File]::WriteAllText($hostsPath, $cleaned, (New-Object Text.UTF8Encoding($false)))
            ipconfig /flushdns | Out-Null
            Write-KaanUiLog -Level "SUCCESS" -Component "Hosts" -Message "hosts kalkani kaldirildi; kullanici girdileri korundu."
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Hosts" -Message "hosts blogu kaldirilamadi: $($_.Exception.Message)"
            return $false
        }
    }

    # ---------- Uygulama ----------
    $variantPath = switch ($Variant) {
        "Base"     { "hosts" }
        "FakeNews" { "alternates/fakenews/hosts" }
        "Gambling" { "alternates/gambling/hosts" }
        "Porn"     { "alternates/porn/hosts" }
        "Social"   { "alternates/social/hosts" }
        "Full"     { "alternates/fakenews-gambling-porn-social/hosts" }
    }
    $url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/$variantPath"

    if ($isDryRun) {
        $plannedSource = if ($null -ne $sync -and $sync.Offline -eq $true) { "yerel kopyadan ($Variant)" } else { "$url adresinden (olmazsa yerel kopyadan)" }
        Write-KaanUiLog -Level "INFO" -Component "Hosts" -Message "[DryRun] Liste $plannedSource alinip hosts dosyasina isaretli blok olarak yazilacak."
        return $true
    }

    try {
        $backupDir = Get-KaanBackupRoot
        if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
        Copy-Item -LiteralPath $hostsPath -Destination (Join-Path $backupDir ("hosts_{0}.bak" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))) -Force -ErrorAction Stop

        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Hosts" -Message "TLS 1.2 zorlanamadi: $($_.Exception.Message)"
        }

        # Liste her gun guncellenir: agdan once indirilir. Cevrimdisi kipte ($sync.Offline) ag hic
        # denenmez; aksi halde indirme zaman asimi yerel kopyayi dakikalarca bekletirdi.
        $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)
        $downloaded = $null
        if (-not $isOffline) {
            $previousProgress = $ProgressPreference
            $ProgressPreference = 'SilentlyContinue'
            try {
                # A captive or blocked network would otherwise hold the local fallback below for minutes
                $downloaded = (Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop).Content
                $sourceLabel = $url
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Hosts" -Message "Liste indirilemedi ($($_.Exception.Message)); yerel kopya deneniyor."
            } finally {
                $ProgressPreference = $previousProgress
            }
        }

        # 1. Yerel kopya: KaanUtil ile gelen, manifestte SHA-256'si sabitlenmis arsiv. Her varyanti
        #    '<Variant>/hosts' olarak tasir; secilen varyant okunur, Base'e dusulmez.
        if ([string]::IsNullOrWhiteSpace($downloaded)) {
            $bundle = Get-KaanAssetPath -RelativePath 'assets\offline\stevenblack-hosts.zip' -Verify
            if ($bundle) {
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $archive = [IO.Compression.ZipFile]::OpenRead($bundle)
                try {
                    $entry = $archive.GetEntry("$Variant/hosts")
                    if ($null -ne $entry) {
                        $reader = New-Object IO.StreamReader -ArgumentList $entry.Open(), ([Text.Encoding]::UTF8)
                        try { $downloaded = $reader.ReadToEnd() } finally { $reader.Dispose() }
                        $sourceLabel = "$bundle ($Variant/hosts)"
                        Write-KaanUiLog -Level "INFO" -Component "Hosts" -Message "Paketle gelen dogrulanmis liste kullaniliyor: $sourceLabel"
                    }
                } finally {
                    $archive.Dispose()
                }
            }
        }

        # 2. Yerel depo hub'indaki StevenBlack/hosts klonu. Hub'da klasor adi depo adindan FARKLI
        #    olabildigi icin (olculdu: "StevenBlack-hosts") cozum git origin uzerinden. Indirmeyle ayni
        #    goreli yol kullanilir; onceden her varyant icin Base 'hosts' okunuyordu.
        if ([string]::IsNullOrWhiteSpace($downloaded)) {
            $localHosts = Get-KaanRepoHubPath -Repo 'StevenBlack/hosts' -RelativePath $variantPath
            if (-not [string]::IsNullOrWhiteSpace($localHosts) -and (Test-Path -LiteralPath $localHosts -PathType Leaf)) {
                $downloaded = [IO.File]::ReadAllText($localHosts)
                $sourceLabel = $localHosts
                Write-KaanUiLog -Level "INFO" -Component "Hosts" -Message "Yerel hub kopyasi kullaniliyor: $localHosts"
            }
        }

        if ([string]::IsNullOrWhiteSpace($downloaded)) {
            throw "Engelleme listesi ($Variant) ne indirilebildi ne de yerel kopyada bulundu."
        }

        # Yalniz gercek yonlendirme satirlarini al; listenin kendi yorum basligini alma.
        $entries = @($downloaded -split "`r?`n" | Where-Object { $_ -match '^\s*0\.0\.0\.0\s+\S' })
        if ($entries.Count -lt 100) { throw "Indirilen liste beklenenden kucuk ($($entries.Count) satir); yazilmadi." }

        # Once eski blogu temizle (yeniden uygulamada cift yazmayi onler).
        $current = Get-Content -LiteralPath $hostsPath -Raw -Encoding UTF8
        $pattern = '(?s)\r?\n?' + [regex]::Escape($beginMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
        $current = [regex]::Replace($current, $pattern, "`r`n").TrimEnd()

        $block = New-Object System.Text.StringBuilder
        [void]$block.AppendLine($current)
        [void]$block.AppendLine("")
        [void]$block.AppendLine($beginMark)
        [void]$block.AppendLine("# Kaynak : $sourceLabel")
        [void]$block.AppendLine("# Tarih  : $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
        [void]$block.AppendLine("# Girdi  : $($entries.Count)")
        foreach ($entry in $entries) { [void]$block.AppendLine($entry.Trim()) }
        [void]$block.AppendLine($endMark)

        [IO.File]::WriteAllText($hostsPath, $block.ToString(), (New-Object Text.UTF8Encoding($false)))
        ipconfig /flushdns | Out-Null
        Write-KaanUiLog -Level "SUCCESS" -Component "Hosts" -Message "hosts kalkani uygulandi: $($entries.Count) alan adi engellendi ($Variant)."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Hosts" -Message "hosts kalkani uygulanamadi: $($_.Exception.Message)"
        return $false
    }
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
    $basarisiz = @($sonuclar | Where-Object { $_ -is [bool] -and -not $_ }).Count
    if ($basarisiz -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Polish" -Message "Windows iyilestirme adimlarindan $basarisiz tanesi basarisiz oldu (24H2 varsayili degerler dokumante onaylandi)."
        return $false
    }
    return $true
}
