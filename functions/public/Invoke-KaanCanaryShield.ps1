function Invoke-KaanCanaryShield {
    <#
    .SYNOPSIS
        InfoStealer tespiti icin tuzak (honeypot) dosyalari yerlestirir.
    .DESCRIPTION
        Invoke-KaanCanarySentry -DeployDecoys ile ayni islemdir: tuzaklari InfoStealer'larin
        okudugu yollara (kurulu olmayan programlar icin) yerlestirir, her birine okuma denetim
        kurali (SACL) yazar ve dosya sistemi denetimini acar; okumalar olay 4663 olarak kaydedilir.
    #>
    [CmdletBinding()]
    param(
        [switch]$AuditOnly,
        [switch]$DryRun
    )

    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "Canary tuzak dosyalari yapilandiriliyor..."

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "[WHATIF] Canary tuzaklari konumlandirilacakti."
        return $true
    }

    try {
        # Invoke-KaanCanarySentry reports what it placed and whether reads are audited
        return (Invoke-KaanCanarySentry -DeployDecoys -DryRun:$false)
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "CanaryShield" -Message "Canary kalkanı kurulamadi: $($_.Exception.Message)"
        return $false
    }
}
