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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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

    # Record original service and DISM state BEFORE mutating registry/services/DISM (First-Backup-Wins)
    if (-not $isDryRun) {
        $existingStateBackup = Get-KaanTrustedBackupFile -Filter "RecallShield_*.json" -Component "RecallShield"
        if (-not $existingStateBackup) {
            try {
                $svcState = @{}
                $s = Get-Service -Name 'WSAIFabricSvc' -ErrorAction SilentlyContinue
                if ($s) {
                    $st = if ($s.PSObject.Properties['StartType'] -and $s.StartType) {
                        [string]$s.StartType
                    } elseif ($s.PSObject.Properties['StartMode'] -and $s.StartMode) {
                        [string]$s.StartMode
                    } else {
                        'Manual'
                    }
                    if ($st -eq 'Auto') { $st = 'Automatic' }
                    $svcState['WSAIFabricSvc'] = $st
                }
                $osBuildPre = [Environment]::OSVersion.Version.Build
                $originalRecallState = 'Absent'
                if ($osBuildPre -ge 26100) {
                    $recallFeat = Get-WindowsOptionalFeature -Online -FeatureName Recall -ErrorAction SilentlyContinue
                    $originalRecallState = if ($recallFeat) { [string]$recallFeat.State } else { 'Absent' }
                }
                $statePayload = [pscustomobject]@{
                    Services            = $svcState
                    OriginalRecallState = $originalRecallState
                    Timestamp           = (Get-Date -Format 'o')
                } | ConvertTo-Json -Depth 3
                $backupName = "RecallShield_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss')
                $null = Save-KaanTrustedBackupFile -Name $backupName -Content $statePayload -Component "RecallShield"
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "RecallShield" -Message "Recall durum yedegi alinamadi, degisiklik IPTAL edildi: $($_.Exception.Message)"
                return $false
            }
        }
    }

    # Gizlilik kalkaninin yarim uygulanmasi sessizce gecilemez: kullanici Recall'in
    # kapali oldugunu sanip ekran yakalamaya devam eden bir sistemde calisir.
    $result = Set-KaanPolicyBundle -BundleName "RecallShield" -Values $values -Component "RecallShield" -DryRun:$isDryRun
    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "RecallShield" -Message "Recall/Copilot gizlilik kalkani EKSIK uygulandi; ayrinti icin gunluge bakin."
        return $false
    }

    # WSAIFabricSvc service handling
    $svcNames = @('WSAIFabricSvc')
    $overallOk = $true
    foreach ($sName in $svcNames) {
        $svc = Get-Service -Name $sName -ErrorAction SilentlyContinue
        if ($svc) {
            Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "AI Servisi durdurulup Manual moda aliniyor: $sName"
            if (-not $isDryRun) {
                try {
                    if ($svc.Status -eq 'Running') {
                        Stop-Service -Name $sName -Force -ErrorAction Stop
                    }
                    Set-Service -Name $sName -StartupType Manual -ErrorAction Stop
                } catch {
                    $overallOk = $false
                    Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "Servis durumu degistirilemedi ($sName): $($_.Exception.Message)"
                }
            }
        }
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "[DryRun] Windows Recall istege bagli ozelligi devre disi birakilacak (DISM atlandi)."
        return $true
    }

    # DISM / Optional Feature: Recall paketini devre disi birak (yalniz Win11 24H2+)
    $osBuild = [Environment]::OSVersion.Version.Build
    if ($osBuild -ge 26100) {
        try {
            $recallFeature = Get-WindowsOptionalFeature -Online -FeatureName Recall -ErrorAction Stop
            if ($recallFeature -and [string]$recallFeature.State -notin @('Disabled', 'DisablePending')) {
                Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Windows Recall istege bagli ozelligi devre disi birakiliyor..."
                Disable-WindowsOptionalFeature -Online -FeatureName Recall -NoRestart -ErrorAction Stop | Out-Null
            }
        } catch {
            $overallOk = $false
            Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "Recall istege bagli ozelligi devre disi birakilamadi: $($_.Exception.Message)"
        }
    } else {
        Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Build $osBuild (< 26100): DISM Recall ozelligi adimi atlandi."
    }

    if (-not $overallOk) {
        Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "Recall/Copilot kalkani kismi tamamlandi; bazi servis/DISM adimlari basarisiz oldu."
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "RecallShield" -Message "Windows Recall ve Copilot AI gizlilik kalkani basariyla uygulandi ($($values.Count) ayar)."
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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
        @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "ShowCopilotButton"; Type = "DWord"; Value = 0 },
        @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "RecallPin"; Type = "DWord"; Value = 0 }
    )
}
