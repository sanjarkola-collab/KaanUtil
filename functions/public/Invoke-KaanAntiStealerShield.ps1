function Invoke-KaanAntiStealerShield {
    <#
    .SYNOPSIS
        LSA RunAsPPL, 19 Defender ASR Kurali, ScriptBlock Gunlukleme ve Tehdit Korumasini uygular veya geri alir.
    .DESCRIPTION
        InfoStealer (RedLine, Lumma, Vidar, Stealc vb.) ve Credential Harvesting saldirilarina
        karsi uc noktayi kernel ve PowerShell AST seviyesinde guclendirir:
        1. LSA Protection (RunAsPPL): LSASS bellek dokumunu ve parola calmari engeller.
        2. 19 Microsoft ASR Kurali: Supheli cocuk surec, obfuscated script ve ransomware engeli.
        3. PowerShell ScriptBlock & Modul Gunlukleme: Bellek ici zararli betikleri Event Log'a kaydeder.
        4. Riskli Defender Muafiyetlerini Temizleme: Kok dizin veya %TEMP% muafiyetlerini kaldirir.
    .PARAMETER Undo
        Anti-Stealer kalkani tarafindan uygulanan kayitlari ve endpoint kurallarini geri alir.
    .PARAMETER DryRun
        Sistemde degisiklik yapmadan adimlari simule eder.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanAntiStealerShield -DryRun:$isDryRun)
    }

    $bundleName = "AntiStealer_Shield"

    Write-KaanUiLog -Level "INFO" -Component "AntiStealer" -Message "Anti-Stealer ve Kimlik Bilgisi Kalkani etkinlestiriliyor..."

    # 1. PowerShell ScriptBlock & Modul Gunlukleme (AST Tehdit Izleme)
    $psLoggingValues = @(
        @{
            Path  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'
            Name  = 'EnableScriptBlockLogging'
            Type  = 'DWord'
            Value = 1
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging'
            Name  = 'EnableModuleLogging'
            Type  = 'DWord'
            Value = 1
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames'
            Name  = '*'
            Type  = 'String'
            Value = '*'
        }
    )

    $policyResult = Set-KaanPolicyBundle -BundleName $bundleName -Values $psLoggingValues -Component "AntiStealer" -DryRun:$isDryRun

    # 2. LSA RunAsPPL ve 19 ASR Kuralini Tetikle
    $hardeningResult = Invoke-KaanEndpointHardening -EnableLsaProtection -ClearRiskyExclusions -AsrActionMode "Block" -AllAsrRules -DryRun:$isDryRun

    $overallSuccess = $policyResult -and $hardeningResult
    if ($overallSuccess) {
        Write-KaanUiLog -Level "SUCCESS" -Component "AntiStealer" -Message "Anti-Stealer Kalkani basariyla devreye alindi! (LSA RunAsPPL, 19 ASR Kurali ve ScriptBlock Gunlugu Aktif)"
    } else {
        Write-KaanUiLog -Level "WARN" -Component "AntiStealer" -Message "Anti-Stealer Kalkani bazi bilesenler haricinde uygulandi."
    }

    return $overallSuccess
}