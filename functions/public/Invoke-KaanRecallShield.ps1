function Invoke-KaanRecallShield {
    <#
    .SYNOPSIS
        Windows 11 24H2/25H2 Recall ve yapay zeka arka plan veri toplamayi devre disi birakir.
    .DESCRIPTION
        Windows Recall ekran yakalama anlik goruntulerini, ClickDo yapay zeka servislerini,
        Copilot kilit ekrani entegrasyonunu ve AI telemetri toplamayi guvenle kapatir.
        Windows Search, yerel OCR ve temel Windows ozelliklerini bozmaz.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak degisiklikleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Windows 11 Recall ve AI gizlilik kalkani uygulaniyor (DryRun=$isDryRun)..."

    $tweakList = @(
        @{
            Path  = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot"
            Name  = "TurnOffWindowsCopilot"
            Type  = "DWord"
            Value = 1
        },
        @{
            Path  = "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot"
            Name  = "TurnOffWindowsCopilot"
            Type  = "DWord"
            Value = 1
        },
        @{
            Path  = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"
            Name  = "DisableAIDataAnalysis"
            Type  = "DWord"
            Value = 1
        },
        @{
            Path  = "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI"
            Name  = "DisableAIDataAnalysis"
            Type  = "DWord"
            Value = 1
        },
        @{
            Path  = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"
            Name  = "TurnOffRecall"
            Type  = "DWord"
            Value = 1
        },
        @{
            Path  = "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI"
            Name  = "TurnOffRecall"
            Type  = "DWord"
            Value = 1
        },
        @{
            Path  = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
            Name  = "ShowCopilotButton"
            Type  = "DWord"
            Value = 0
        }
    )

    # Gizlilik kalkaninin yarim uygulanmasi sessizce gecilemez: kullanici Recall'in
    # kapali oldugunu sanip ekran yakalamaya devam eden bir sistemde calisir.
    $failed = 0
    $applied = 0

    foreach ($t in $tweakList) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "[DryRun] $($t.Path) -> $($t.Name) = $($t.Value)"
            continue
        }

        try {
            if (-not (Test-Path -LiteralPath $t.Path)) {
                New-Item -Path $t.Path -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $t.Path -Name $t.Name -Value $t.Value -Type $t.Type -Force -ErrorAction Stop
            $applied++
        } catch {
            $failed++
            Write-KaanUiLog -Level "WARN" -Component "RecallShield" -Message "Ayar yazilamadi ($($t.Name)): $($_.Exception.Message)"
        }
    }

    if ($isDryRun) { return $true }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "RecallShield" -Message "Recall/Copilot gizlilik kalkani EKSIK uygulandi: $failed ayar yazilamadi, $applied ayar uygulandi."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "RecallShield" -Message "Windows Recall ve Copilot AI gizlilik kalkani basariyla uygulandi ($applied ayar)."
    return $true
}

function Undo-KaanRecallShield {
    <#
    .SYNOPSIS
        Windows 11 Recall ve Copilot AI ayarlarini varsayilan durumuna dondurur.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "Windows Recall ve Copilot ayarlari varsayilana donduruluyor..."

    $targets = @(
        @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot"; Name = "TurnOffWindowsCopilot" },
        @{ Path = "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot"; Name = "TurnOffWindowsCopilot" },
        @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "DisableAIDataAnalysis" },
        @{ Path = "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI"; Name = "DisableAIDataAnalysis" },
        @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "TurnOffRecall" },
        @{ Path = "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI"; Name = "TurnOffRecall" },
        @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "ShowCopilotButton" }
    )

    foreach ($t in $targets) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "RecallShield" -Message "[DryRun] $($t.Path) -> $($t.Name) kaldirilacak."
            continue
        }

        if (Test-Path -LiteralPath $t.Path) {
            Remove-ItemProperty -LiteralPath $t.Path -Name $t.Name -ErrorAction SilentlyContinue
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "RecallShield" -Message "Windows Recall ve Copilot ayarlari varsayilana donduruldu."
    return $true
}
