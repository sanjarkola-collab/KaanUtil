function Get-KaanAiPolicyCatalog {
    <#
    .SYNOPSIS
        2026 Windows 11 AI, Copilot, Recall, Uygulama AI, Deep De-AI ve OFGB reklam
        politikalari icin TEK merkezi kaynak (Single Source of Truth).
    .DESCRIPTION
        Invoke-KaanAiDebloat.ps1 (CLI/toplu akis) ve Invoke-KaanWindowsPolish.ps1
        (UI bireysel paketleri) ayni politika katalogunu kullanir; boylece Paint,
        Notepad, Edge, Office Copilot, WritingAssistant, Chrome AI ve 2026 Deep De-AI
        (Gaming Copilot, Settings Search AI, Photos/Snipping AI, Input Insights,
        AI Voice/Studio Effects) tek yerden yonetilir ve %100 geri alinabilir.
    .PARAMETER Section
        Dondurulecek politika bolumu: Recall, Copilot, ClickToDo, AppAi, ChromeAi, DeepAi,
        DeepAiExtended, OfgbAds (tam 15 OFGB/Store anahtari), OfgbAdsExtended, All.
    .OUTPUTS
        [hashtable[]]
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('Recall', 'Copilot', 'ClickToDo', 'AppAi', 'ChromeAi', 'DeepAi', 'DeepAiExtended', 'OfgbAds', 'OfgbAdsExtended', 'All')]
        [string]$Section = 'All'
    )

    $values = New-Object System.Collections.Generic.List[object]

    if ($Section -in @('Recall', 'All')) {
        foreach ($p in @(
            'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI',
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'
        )) {
            $values.Add(@{ Path = $p; Name = 'DisableAIDataAnalysis'; Type = 'DWord'; Value = 1 })
            $values.Add(@{ Path = $p; Name = 'DisableClickToDo';      Type = 'DWord'; Value = 1 })
        }
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'AllowRecallEnablement';  Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'AllowRecallExport';      Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'TurnOffSavingSnapshots'; Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'RecallPin'; Type = 'DWord'; Value = 0 })
    }

    if ($Section -eq 'ClickToDo') {
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'DisableClickToDo'; Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name = 'DisableClickToDo'; Type = 'DWord'; Value = 1 })
    }

    if ($Section -in @('Copilot', 'All')) {
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot'; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot'; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowCopilotButton'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'CopilotPWAPin'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarCompanion'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowCopilotNudges'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\WindowsCopilot'; Name = 'AllowCopilotRuntime'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\Shell\Copilot\BingChat'; Name = 'IsUserEligible'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\Shell\Copilot\BingChat'; Name = 'IsUserEligible'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked'; Name = '{CB3B0003-8088-4EDE-8769-8B354AB2FF8C}'; Type = 'String'; Value = '' })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\ContextMenu\Preferences\extensions\Microsoft.MicrosoftOfficeHub_8wekyb3d8bbwe'; Name = 'Enabled'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\ContextMenu\DefaultState\extensions\Microsoft.MicrosoftOfficeHub_8wekyb3d8bbwe'; Name = 'Enabled'; Type = 'DWord'; Value = 0 })
    }

    if ($Section -in @('AppAi', 'All')) {
        $paint = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'
        foreach ($name in @('DisableCocreator', 'DisableGenerativeFill', 'DisableImageCreator', 'DisableGenerativeErase', 'DisableRemoveBackground')) {
            $values.Add(@{ Path = $paint; Name = $name; Type = 'DWord'; Value = 1 })
        }
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\WindowsNotepad'; Name = 'DisableAIFeatures'; Type = 'DWord'; Value = 1 })

        $edge = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
        $values.Add(@{ Path = $edge; Name = 'CopilotPageContext';                          Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'CopilotCDPPageContext';                       Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'EdgeEntraCopilotPageContext';                 Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'HubsSidebarEnabled';                          Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'EdgeHistoryAISearchEnabled';                  Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'ComposeInlineEnabled';                        Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'NewTabPageBingChatEnabled';                   Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'GenAILocalFoundationalModelSettings';         Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = $edge; Name = 'Microsoft365CopilotChatIconEnabled';          Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'BuiltInAIAPIsEnabled';                        Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'AIGenThemesEnabled';                          Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'ShareBrowsingHistoryWithCopilotSearchAllowed'; Type = 'DWord'; Value = 0 })
        # MIT zoicware/RemoveWindowsAI (2026-12-28): Edge Copilot Mode / NTP / M365 auto-open / Address bar AI
        $values.Add(@{ Path = $edge; Name = 'AllowBrowsingWithCopilot';                    Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'CopilotNewTabPageEnabled';                    Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'M365LinksAutoOpenCopilotEnabled';             Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'CopilotAddressBarSuggestionsEnabled';         Type = 'DWord'; Value = 0 })
        # MIT Raphire/Win11Debloat #1004 (2026-12-29): Edge Copilot Cowork / Remix / Blueprint GWA AI
        $values.Add(@{ Path = $edge; Name = 'CopilotCoworkToolActionsEnabled';             Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'RemixAvailability';                           Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $edge; Name = 'BlueprintGWAAvailability';                    Type = 'DWord'; Value = 0 })

        $officeCommon  = 'HKLM:\SOFTWARE\Policies\Microsoft\office\16.0\common'
        $officeWriting = 'HKCU:\Software\Policies\Microsoft\office\16.0\writingassistant'
        $values.Add(@{ Path = $officeCommon;  Name = 'copilotdevicecodetabpreinstall';              Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $officeCommon;  Name = 'copilotdevicefileuploadenabled';              Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $officeCommon;  Name = 'copilotdevicereadenabled';                    Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $officeCommon;  Name = 'copilotdevicesearchenabled';                  Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $officeCommon;  Name = 'copilotdevicewriteenabled';                   Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\office\16.0\common\ai\training\general'; Name = 'disabletraining'; Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = $officeWriting; Name = 'writingassistantadminchoice';                 Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $officeWriting; Name = 'writingassistantinstallandstartupadminchoice'; Type = 'DWord'; Value = 0 })
    }

    if ($Section -in @('ChromeAi', 'All')) {
        $chrome = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
        $values.Add(@{ Path = $chrome; Name = 'AIModeSettings';        Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = $chrome; Name = 'GeminiSettings';        Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = $chrome; Name = 'GenAiDefaultSettings';  Type = 'DWord'; Value = 2 })
        $values.Add(@{ Path = $chrome; Name = 'HelpMeWriteSettings';   Type = 'DWord'; Value = 2 })
        $values.Add(@{ Path = $chrome; Name = 'TabCompareSettings';    Type = 'DWord'; Value = 2 })
        $values.Add(@{ Path = $chrome; Name = 'HistorySearchSettings'; Type = 'DWord'; Value = 2 })
        $values.Add(@{ Path = $chrome; Name = 'CreateThemesSettings';  Type = 'DWord'; Value = 2 })
    }

    if ($Section -in @('DeepAi', 'DeepAiExtended', 'All')) {
        # 2026 Deep De-AI policies (MIT zoicware/RemoveWindowsAI)
        # 1. Gaming Copilot (Game Bar)
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\GameBar';                        Name = 'AllowGameBarCopilot';   Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\GameBar';                        Name = 'ShowCopilotInGameBar';  Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR';       Name = 'AllowGameBarCopilot';   Type = 'DWord'; Value = 0 })
        # 2. Settings Search AI Agent
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableSettingsAgent';  Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableSettingsAgent';  Type = 'DWord'; Value = 1 })
        # 3. Photos & Snipping Tool AI
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Photos';        Name = 'DisableAIFeatures';     Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Photos';        Name = 'DisableImageSearch';    Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\SnippingTool';  Name = 'DisableAIFeatures';     Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\SnippingTool';  Name = 'DisableTextActions';    Type = 'DWord'; Value = 1 })
        # 4. AI Voice Clarity / Windows Studio Effects
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableVoiceClarity';   Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableStudioEffects';  Type = 'DWord'; Value = 1 })
        # 5. System AI Models Capability Access (24H2/25H2 — MIT zoicware/RemoveWindowsAI)
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\systemAIModels'; Name = 'Value'; Type = 'String'; Value = 'Deny' })
        # 6. 2026 Agentic OS Connectors/Workspaces, AppPrivacy AI, Copilot Hardware Key & M365/Voice/Insights (MIT zoicware/RemoveWindowsAI 2026-12-28)
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableAgentConnectors';       Type = 'DWord';  Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableAgentWorkspaces';       Type = 'DWord';  Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';     Name = 'DisableRemoteAgentConnectors'; Type = 'DWord';  Value = 1 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy';    Name = 'LetAppsAccessSystemAIModels';  Type = 'DWord';  Value = 2 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy';    Name = 'LetAppsAccessForegroundText';  Type = 'DWord';  Value = 2 })
        $values.Add(@{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\CopilotKey';    Name = 'SetCopilotHardwareKey';        Type = 'String'; Value = ' ' })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent';  Name = 'DisableCopilotPinScreen';      Type = 'DWord';  Value = 1 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\M365Copilot'; Name = 'AutoStartDelayEnabled';    Type = 'DWord';  Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\M365Copilot'; Name = 'IsCompanionWindowAvailable'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\VoiceActivation\UserPreferenceForAllApps'; Name = 'AgentActivationEnabled'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\input\Settings';                 Name = 'InsightsEnabled';              Type = 'DWord';  Value = 0 })

        if ($Section -in @('DeepAiExtended', 'All')) {
            # Extended batch-only keys (owned individually by WPFTweaksDisableSearchDynamicContent & WPFTweaksTelemetry in UI)
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'; Name = 'IsDynamicSearchBoxEnabled'; Type = 'DWord'; Value = 0 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\InputPersonalization';           Name = 'RestrictImplicitInkCollection';  Type = 'DWord'; Value = 1 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\InputPersonalization';           Name = 'RestrictImplicitTextCollection'; Type = 'DWord'; Value = 1 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore'; Name = 'HarvestContacts'; Type = 'DWord'; Value = 0 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Personalization\Settings';       Name = 'AcceptedPrivacyPolicy'; Type = 'DWord'; Value = 0 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy'; Name = 'HasAccepted'; Type = 'DWord'; Value = 0 })
        }
    }

    if ($Section -in @('OfgbAds', 'OfgbAdsExtended', 'All')) {
        $cdm = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        $adv = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
        $values.Add(@{ Path = $adv; Name = 'ShowSyncProviderNotifications'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = $adv; Name = 'Start_IrisRecommendations';     Type = 'DWord'; Value = 0 })
        foreach ($k in @(
            'RotatingLockScreenOverlayEnabled',
            'SubscribedContent-338387Enabled',
            'SubscribedContent-338393Enabled',
            'SubscribedContent-353694Enabled',
            'SubscribedContent-353696Enabled',
            'SubscribedContent-338389Enabled',
            'SubscribedContent-310093Enabled'
        )) {
            $values.Add(@{ Path = $cdm; Name = $k; Type = 'DWord'; Value = 0 })
        }
        $values.Add(@{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\UserProfileEngagement'; Name = 'ScoobeSystemSettingEnabled'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.ActionCenter.SmartOptOut'; Name = 'Enabled'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer'; Name = 'DisableSearchBoxSuggestions'; Type = 'DWord'; Value = 1 })
        $values.Add(@{ Path = 'HKCU:\SOFTWARE\Policies\Microsoft\Edge'; Name = 'WebWidgetAllowed'; Type = 'DWord'; Value = 0 })
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; Name = 'DisableWebSearch'; Type = 'DWord'; Value = 1 })
        # Win11Debloat #994: Microsoft Store arama onerilerini kapat
        $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings'; Name = 'IsStoreSuggestionsEnabled'; Type = 'DWord'; Value = 0 })
        # Win11Debloat Disable_Settings_365_Ads.reg: Ayarlar Ana Sayfa Microsoft 365 banner reklamlarini kapat
        $values.Add(@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableConsumerAccountStateContent'; Type = 'DWord'; Value = 1 })

        if ($Section -in @('OfgbAdsExtended', 'All')) {
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo'; Name = 'Enabled'; Type = 'DWord'; Value = 0 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy'; Name = 'TailoredExperiencesWithDiagnosticDataEnabled'; Type = 'DWord'; Value = 0 })
            $values.Add(@{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'BingSearchEnabled'; Type = 'DWord'; Value = 0 })
        }
    }

    return $values.ToArray()
}

function Get-KaanAiScheduledTaskPaths {
    <#
    .SYNOPSIS
        2026 Deep De-AI kapsaminda guvenle devre disi birakilabilir AI/Recall/Copilot
        zamanlanmis gorev yollarini dondurur.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()

    return @(
        '\Microsoft\Windows\WindowsAI\*',
        '\Microsoft\Windows\Recall\*',
        '\Microsoft\Windows\Copilot\*',
        '\Microsoft\Windows\Application Experience\AitAgent'
    )
}
