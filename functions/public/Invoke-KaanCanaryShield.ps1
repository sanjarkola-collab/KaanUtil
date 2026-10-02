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
    param(
        [switch]$AuditOnly,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "Canary tuzak dosyalari kaldiriliyor (DryRun=$isDryRun)..."
        return (Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "Canary tuzak dosyalari yapilandiriliyor (DryRun=$isDryRun)..."

    try {
        return (Invoke-KaanCanarySentry -DeployDecoys -DryRun:$isDryRun)
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "CanaryShield" -Message "Canary kalkani kurulamadi: $($_.Exception.Message)"
        return $false
    }
}