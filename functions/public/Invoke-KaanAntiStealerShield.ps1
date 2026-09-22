function Invoke-KaanAntiStealerShield {
    <#
    .SYNOPSIS
        LSA RunAsPPL, 19 Defender ASR Kuralı, ScriptBlock Günlükleme ve Tehdit Korumasını uygular.
    .DESCRIPTION
        InfoStealer (RedLine, Lumma, Vidar, Stealc vb.) ve Credential Harvesting saldırılarına
        karşı uç noktayı kernel ve PowerShell AST seviyesinde güçlendirir:
        1. LSA Protection (RunAsPPL): LSASS bellek dökümünü ve parola çalmayı engeller.
        2. 19 Microsoft ASR Kuralı: Şüpheli çocuk süreç, obfuscated script ve ransomware engeli.
        3. PowerShell ScriptBlock & Modül Günlükleme: Bellek içi zararlı betikleri Event Log'a kaydeder.
        4. Riskli Defender Muafiyetlerini Temizleme: Kök dizin veya %TEMP% muafiyetlerini kaldırır.
    .PARAMETER DryRun
        Sistemde değişiklik yapmadan adımları simüle eder.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = "AntiStealer_Shield"

    Write-KaanUiLog -Level "INFO" -Component "AntiStealer" -Message "Anti-Stealer ve Kimlik Bilgisi Kalkanı etkinleştiriliyor..."

    # 1. PowerShell ScriptBlock & Modül Günlükleme (AST Tehdit İzleme)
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
        # 'EnableModuleLogging=1' TEK BASINA HICBIR SEY LOGLAMAZ.
        #
        # Modul gunlugu, HANGI modullerin izlenecegini ayrica bekler; bu liste
        # ModuleLogging\ModuleNames alt anahtarindadir ve BOSSA hicbir 4103
        # olayi uretilmez. Onceki surumde bu alt anahtar HIC YAZILMIYORDU, yani
        # politika "Etkin" gorunuyor, gpresult/registry denetimi yesil veriyor
        # ama olay gunlugune TEK BIR SATIR bile dusmuyordu. Bir tehdit avcisi
        # icin bu, olmayan bir gorunurluge guvenmek demektir.
        #
        # Olcum (bu makine): ScriptBlockLogging acikken son 2 gunde 4104
        # olayi = 5; ModuleLogging icin 4103 olayi = 0.
        #
        # '*' = tum moduller (Microsoft'un belgeledigi joker).
        @{
            Path  = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames'
            Name  = '*'
            Type  = 'String'
            Value = '*'
        }
    )

    $policyResult = Set-KaanPolicyBundle -BundleName $bundleName -Values $psLoggingValues -Component "AntiStealer" -DryRun:$isDryRun

    # 2. LSA RunAsPPL ve 19 ASR Kuralını Tetikle
    # -AllAsrRules ZORUNLU: bu anahtar olmadan Invoke-KaanEndpointHardening yalnizca
    # 6 Tier-1 kuralini uygulayan varsayilan listeyi kullaniyordu; asagidaki
    # "19 ASR Kurali Aktif" mesaji ise 19 kuralin uygulandigini soyluyordu.
    # Guvenlik uzmani kullanici 19/19 korunduguna guvenip 6/19 ile calisiyordu.
    $hardeningResult = Invoke-KaanEndpointHardening -EnableLsaProtection -ClearRiskyExclusions -AsrActionMode "Block" -AllAsrRules -DryRun:$isDryRun

    $overallSuccess = $policyResult -and $hardeningResult
    if ($overallSuccess) {
        Write-KaanUiLog -Level "SUCCESS" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı başarıyla devreye alındı! (LSA RunAsPPL, 19 ASR Kuralı ve ScriptBlock Günlüğü Aktif)"
    } else {
        Write-KaanUiLog -Level "WARN" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı bazı bileşenler haricinde uygulandı."
    }

    return $overallSuccess
}