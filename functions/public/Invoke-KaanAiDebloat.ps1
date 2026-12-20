function Invoke-KaanAiDebloat {
    <#
    .SYNOPSIS
        Windows 11 Recall, Copilot, Paint/Notepad/Edge AI özelliklerini ve OFGB reklamlarını kapatır.
    .DESCRIPTION
        Tum yazmalar TEK bir ilke demeti ("AiDebloat") uzerinden yapilir:
        Set-KaanPolicyBundle her degerin onceki durumunu degisiklikten ONCE
        yedekler ve deger o sirada yoksa '__ABSENT__' isaretler. Boylece
        Undo-KaanAiDebloat gercek orijinal duruma donebilir.

        Onceki surum her degeri dogrudan Set-KaanRegistry ile yaziyordu;
        Set-KaanRegistry hicbir yedek almadigi icin geri alma tarafi elle
        yazilmis kismi bir listeye mahkumdu ve yazilan ~30 degerin cogu
        geri alinamiyordu.
    .PARAMETER DisableRecall
        Windows AI / Recall anlik goruntu ve veri analizi ilkelerini kapatir.
    .PARAMETER DisableCopilot
        Windows Copilot servisini ve gorev cubugu dugmesini kapatir.
    .PARAMETER DisableAppAi
        Paint, Notepad ve Edge icindeki uretken AI ozelliklerini kapatir.
    .PARAMETER DisableOfgbAds
        Kilit ekrani, baslat menusu ve ayarlardaki oneri/reklam yuzeylerini kapatir.
    .PARAMETER ValuesOnly
        Hicbir sey yazmadan demetin deger listesini dondurur; Undo-KaanAiDebloat bunu demet tanimi
        olarak Restore-KaanPolicyBundle -Values'a verir.
    .OUTPUTS
        [bool]; -ValuesOnly ile deger listesi.
    #>
    [CmdletBinding()]
    param(
        [switch]$DisableRecall,
        [switch]$DisableCopilot,
        [switch]$DisableAppAi,
        [switch]$DisableOfgbAds,
        [switch]$ValuesOnly,
        [switch]$DryRun
    )

    $doDisableRecall = if ($PSBoundParameters.ContainsKey('DisableRecall')) { [bool]$DisableRecall } else { $true }
    $doDisableCopilot = if ($PSBoundParameters.ContainsKey('DisableCopilot')) { [bool]$DisableCopilot } else { $true }
    $doDisableAppAi = if ($PSBoundParameters.ContainsKey('DisableAppAi')) { [bool]$DisableAppAi } else { $true }
    $doDisableOfgbAds = if ($PSBoundParameters.ContainsKey('DisableOfgbAds')) { [bool]$DisableOfgbAds } else { $true }

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $ValuesOnly) {
        Write-KaanUiLog -Level "INFO" -Component "Debloat" -Message "Windows 11 AI, Recall, Copilot ve Reklam temizliği başlatılıyor..."
    }

    $values = New-Object System.Collections.Generic.List[object]
    $sections = New-Object System.Collections.Generic.List[string]

    # 1. Windows AI & Recall (Snapshot kaydı ve veri analizi engeli)
    if ($doDisableRecall) {
        foreach ($p in @(
                "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI",
                "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI")) {
            $values.Add(@{ Path = $p; Name = "DisableAIDataAnalysis"; Type = "DWord"; Value = 1 })
            $values.Add(@{ Path = $p; Name = "DisableClickToDo";      Type = "DWord"; Value = 1 })
        }
        $values.Add(@{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "AllowRecallEnablement";  Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "TurnOffSavingSnapshots"; Type = "DWord"; Value = 1 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "RecallPin"; Type = "DWord"; Value = 0 })
        $sections.Add("Windows AI Recall ve Click-to-Do")
    }

    # 2. Windows Copilot
    if ($doDisableCopilot) {
        $values.Add(@{ Path = "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot"; Name = "TurnOffWindowsCopilot"; Type = "DWord"; Value = 1 })
        $values.Add(@{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot"; Name = "TurnOffWindowsCopilot"; Type = "DWord"; Value = 1 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "ShowCopilotButton"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "CopilotPWAPin"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "TaskbarCompanion"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "ShowCopilotNudges"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked"; Name = "{CB3B0003-8088-4EDE-8769-8B354AB2FF8C}"; Type = "String"; Value = "" })
        $sections.Add("Windows Copilot")
    }

    # 3. Paint, Notepad ve Edge AI Özellikleri
    if ($doDisableAppAi) {
        $paintPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint"
        foreach ($name in @("DisableCocreator", "DisableGenerativeFill", "DisableImageCreator", "DisableGenerativeErase", "DisableRemoveBackground")) {
            $values.Add(@{ Path = $paintPath; Name = $name; Type = "DWord"; Value = 1 })
        }
        $values.Add(@{ Path = "HKLM:\SOFTWARE\Policies\WindowsNotepad"; Name = "DisableAIFeatures"; Type = "DWord"; Value = 1 })

        $edgePath = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
        $values.Add(@{ Path = $edgePath; Name = "CopilotCDPPageContext";               Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "CopilotPageContext";                  Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "EdgeEntraCopilotPageContext";         Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "HubsSidebarEnabled";                  Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "Microsoft365CopilotChatIconEnabled";  Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "EdgeHistoryAISearchEnabled";          Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "ComposeInlineEnabled";                Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "GenAILocalFoundationalModelSettings"; Type = "DWord"; Value = 1 })
        $values.Add(@{ Path = $edgePath; Name = "NewTabPageBingChatEnabled";           Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "BuiltInAIAPIsEnabled";                Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "AIGenThemesEnabled";                  Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $edgePath; Name = "ShareBrowsingHistoryWithCopilotSearchAllowed"; Type = "DWord"; Value = 0 })
        $sections.Add("Paint, Notepad ve Edge AI")
    }

    # 4. OFGB Windows 11 Reklam ve Öneri Temizliği
    if ($doDisableOfgbAds) {
        $adv = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        $values.Add(@{ Path = $adv; Name = "ShowSyncProviderNotifications"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = $adv; Name = "Start_IrisRecommendations";     Type = "DWord"; Value = 0 })

        $cdm = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
        foreach ($k in @(
                "RotatingLockScreenOverlayEnabled",
                "SubscribedContent-338387Enabled",
                "SubscribedContent-338393Enabled",
                "SubscribedContent-353694Enabled",
                "SubscribedContent-353696Enabled",
                "SubscribedContent-338389Enabled",
                "SubscribedContent-310093Enabled")) {
            $values.Add(@{ Path = $cdm; Name = $k; Type = "DWord"; Value = 0 })
        }

        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement"; Name = "ScoobeSystemSettingEnabled"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo";       Name = "Enabled";                     Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy";               Name = "TailoredExperiencesWithDiagnosticDataEnabled"; Type = "DWord"; Value = 0 })
        $values.Add(@{ Path = "HKCU:\Software\Policies\Microsoft\Windows\Explorer";                    Name = "DisableSearchBoxSuggestions"; Type = "DWord"; Value = 1 })
        $values.Add(@{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search";                Name = "BingSearchEnabled";           Type = "DWord"; Value = 0 })
        $sections.Add("Kilit ekranı, ayarlar ve başlat menüsü reklamları")
    }

    if ($ValuesOnly) { return $values.ToArray() }

    if ($values.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "Debloat" -Message "Hiçbir AI/reklam bölümü seçilmedi; değişiklik yapılmadı."
        return $false
    }

    $result = Set-KaanPolicyBundle -BundleName "AiDebloat" -Values $values.ToArray() -Component "Debloat" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "Debloat" -Message "AI ve reklam ayarları uygulanamadı; hiçbir değişiklik kalıcı olmayabilir."
        return $false
    }

    foreach ($section in $sections) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Debloat" -Message "$section devre dışı bırakıldı."
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Debloat" -Message "Windows 11 AI & Gizlilik optimizasyonu başarıyla tamamlandı! ($($values.Count) ayar)"
    return $true
}
