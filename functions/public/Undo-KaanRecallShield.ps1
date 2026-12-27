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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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

    $backupFile = Get-KaanTrustedBackupFile -Filter "RecallShield_*.json" -Component "RecallShield"
    if (-not $backupFile) {
        Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Recall durum yedegi bulunamadi; WSAIFabricSvc ve DISM Recall ozelligi degistirilmedi."
        return $true
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "[DryRun] RecallShield durumu geri yuklenecek ($($backupFile.Name))."
        return $true
    }

    $savedState = $null
    try {
        $savedState = Get-Content -LiteralPath $backupFile.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "RecallShield" -Message "Recall durum dosyasi okunamadi: $($_.Exception.Message)"
        return $false
    }

    $restoreOk = $true

    # WSAIFabricSvc service restore
    $svcNames = @('WSAIFabricSvc')
    foreach ($sName in $svcNames) {
        $svc = Get-Service -Name $sName -ErrorAction SilentlyContinue
        if ($svc -and $savedState -and $savedState.Services -and $savedState.Services.PSObject.Properties[$sName] -and -not [string]::IsNullOrWhiteSpace([string]$savedState.Services.$sName)) {
            $targetStartup = [string]$savedState.Services.$sName
            if ($targetStartup -eq 'Auto') { $targetStartup = 'Automatic' }
            try {
                Set-Service -Name $sName -StartupType $targetStartup -ErrorAction Stop
            } catch {
                $restoreOk = $false
                Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "Servis baslangic turu dondurulemedi ($sName): $($_.Exception.Message)"
            }
        }
    }

    # Optional Feature: Yalniz guvenilir yedekte OriginalRecallState -eq 'Enabled' ise geri ac
    try {
        if ($savedState -and [string]$savedState.OriginalRecallState -eq 'Enabled') {
            $recallFeature = Get-WindowsOptionalFeature -Online -FeatureName Recall -ErrorAction SilentlyContinue
            if ($recallFeature) {
                Enable-WindowsOptionalFeature -Online -FeatureName Recall -NoRestart -ErrorAction Stop | Out-Null
            }
        }
    } catch {
        $restoreOk = $false
        Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "Recall ozelligi geri yuklenemedi: $($_.Exception.Message)"
    }

    if (-not $restoreOk) {
        Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "RecallShield geri alma kismen tamamlandi; yedek korunuyor: $($backupFile.FullName)"
        return $false
    }

    Set-KaanBackupFileRestored -Path $backupFile.FullName -Component "RecallShield" | Out-Null

    Write-KaanUiLog -Level "SUCCESS" -Component "RecallShield" -Message "Windows Recall ve Copilot ayarlari onceki durumuna donduruldu."
    return $true
}
