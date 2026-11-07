function Invoke-KaanRecallShield {
    <#
    .SYNOPSIS
        Windows 11 24H2/25H2 Recall anlik goruntu kaydini, Click to Do ve Copilot'u ilkeyle kapatir.
    .DESCRIPTION
        Recall anlik goruntu kaydini ve AI veri analizini (DisableAIDataAnalysis),
        Click to Do ekran analizini ve Copilot'u HKLM ve HKCU ilkeleriyle kapatir,
        gorev cubugundaki Copilot dugmesini gizler. Windows Search ve yerel OCR bozulmaz.

        Tum yazmalar "RecallShield" ilke demeti uzerinden yapilir: her degerin
        onceki durumu degisiklikten ONCE yedeklenir (yoksa '__ABSENT__'), boylece
        Undo-KaanRecallShield kurumsal GPO degerleri dahil gercek orijinal duruma doner.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak degisiklikleri simule eder.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanRecallShield -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Windows 11 Recall ve AI gizlilik kalkani uygulaniyor (DryRun=$isDryRun)..."

    $values = @(Get-KaanRecallShieldValues)

    # Gizlilik kalkaninin yarim uygulanmasi sessizce gecilemez: kullanici Recall'in
    # kapali oldugunu sanip ekran yakalamaya devam eden bir sistemde calisir.
    $result = Set-KaanPolicyBundle -BundleName "RecallShield" -Values $values -Component "RecallShield" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "RecallShield" -Message "Recall/Copilot gizlilik kalkani EKSIK uygulandi; ayrinti icin gunluge bakin."
        return $false
    }

    if ($isDryRun) { return $true }

    Write-KaanUiLog -Level "SUCCESS" -Component "RecallShield" -Message "Windows Recall ve Copilot AI gizlilik kalkani basariyla uygulandi ($($values.Count) ayar)."
    return $true
}

function Undo-KaanRecallShield {
    <#
    .SYNOPSIS
        Invoke-KaanRecallShield degisikliklerini uygulamadan onceki durumuna dondurur.
    .DESCRIPTION
        "RecallShield" demetinin yedeginden gercek onceki degerleri geri yazar;
        uygulamadan once olmayan degerleri siler. Onceden var olan bir ilke
        (orn. kurumsal GPO'nun koydugu TurnOffWindowsCopilot=1) korunur.

        Yedek yoksa (kalkan bu surumden once, yedeksiz uygulanmissa) eski geri
        alma davranisina duser: kalkanin degerlerini ve eski surumun yazdigi
        etkisiz 'TurnOffRecall' degerlerini siler.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak geri almayi simule eder.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Windows Recall ve Copilot ayarlari onceki durumuna donduruluyor..."

    $ai = "Policies\Microsoft\Windows\WindowsAI"
    $defaults = @(Get-KaanRecallShieldValues | ForEach-Object {
            @{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Value = '__ABSENT__' }
        }) + @(
        @{ Path = "HKLM:\SOFTWARE\$ai"; Name = "TurnOffRecall"; Type = "DWord"; Value = '__ABSENT__' },
        @{ Path = "HKCU:\Software\$ai"; Name = "TurnOffRecall"; Type = "DWord"; Value = '__ABSENT__' }
    )

    $result = Restore-KaanPolicyBundle -BundleName "RecallShield" -Defaults $defaults -Component "RecallShield" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "RecallShield" -Message "Recall/Copilot ayarlari geri alinamadi; ayrinti icin gunluge bakin."
        return $false
    }

    if ($isDryRun) { return $true }

    Write-KaanUiLog -Level "SUCCESS" -Component "RecallShield" -Message "Windows Recall ve Copilot ayarlari onceki durumuna donduruldu."
    return $true
}

function Get-KaanRecallShieldValues {
    <#
    .SYNOPSIS
        Recall kalkaninin yazdigi ilke degerlerini dondurur (uygula ve geri al ayni listeyi kullanir).
    .NOTES
        Yalnizca Microsoft'un belgeledigi WindowsAI / WindowsCopilot ilkeleri:
          DisableAIDataAnalysis  - "Turn off saving snapshots for use with Recall"
          DisableClickToDo       - Click to Do ekran analizi
          TurnOffWindowsCopilot  - Copilot (HKLM ve HKCU birlikte)
        Onceki surumun yazdigi 'TurnOffRecall' degerini Windows okumaz;
        kalkan o degerle hicbir sey kapatmiyordu.
    #>
    [CmdletBinding()]
    param()

    $ai = "Policies\Microsoft\Windows\WindowsAI"
    $copilot = "Policies\Microsoft\Windows\WindowsCopilot"
    return @(
        @{ Path = "HKLM:\SOFTWARE\$ai";      Name = "DisableAIDataAnalysis"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\Software\$ai";      Name = "DisableAIDataAnalysis"; Type = "DWord"; Value = 1 },
        @{ Path = "HKLM:\SOFTWARE\$ai";      Name = "AllowRecallEnablement"; Type = "DWord"; Value = 0 },
        @{ Path = "HKLM:\SOFTWARE\$ai";      Name = "TurnOffSavingSnapshots"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\Software\$ai";      Name = "TurnOffSavingSnapshots"; Type = "DWord"; Value = 1 },
        @{ Path = "HKLM:\SOFTWARE\$ai";      Name = "DisableClickToDo";      Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\Software\$ai";      Name = "DisableClickToDo";      Type = "DWord"; Value = 1 },
        @{ Path = "HKLM:\SOFTWARE\$copilot"; Name = "TurnOffWindowsCopilot"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\Software\$copilot"; Name = "TurnOffWindowsCopilot"; Type = "DWord"; Value = 1 },
        @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "ShowCopilotButton"; Type = "DWord"; Value = 0 }
    )
}
