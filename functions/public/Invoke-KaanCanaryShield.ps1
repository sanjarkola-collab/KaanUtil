function Invoke-KaanCanaryShield {
    <#
    .SYNOPSIS
        InfoStealer tespiti icin tuzak (honeypot) dosyalari yerlestirir veya kaldirir.
    .DESCRIPTION
        Invoke-KaanCanarySentry -DeployDecoys ile ayni islemdir: tuzaklari InfoStealer'larin
        okudugu yollara (kurulu olmayan programlar icin) yerlestirir, her birine okuma denetim
        kurali (SACL) yazar ve dosya sistemi denetimini acar; okumalar olay 4663 olarak kaydedilir.
        -Undo parametresi ile tuzaklar kaldirilir ve denetim ayari geri yuklenir.
    .PARAMETER AuditOnly
        Yalnizca denetim kuralini uygular.
    .PARAMETER Undo
        Tuzak dosyalari ve klasorleri kaldirir, denetim ayarini orijinal durumuna dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$AuditOnly,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanCanaryShield -DryRun:$isDryRun)
    }

    if ($AuditOnly) {
        return (Invoke-KaanCanarySentry -Status)
    }

    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "Canary tuzak dosyalari yapilandiriliyor (DryRun=$isDryRun)..."

    try {
        $deployResult = Invoke-KaanCanarySentry -DeployDecoys -DryRun:$isDryRun
        if (-not $deployResult) {
            return $false
        }

        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "CanaryShield" -Message "Canary kalkani kurulamadi: $($_.Exception.Message)"
        return $false
    }
}