function Undo-KaanCanaryShield {
    <#
    .SYNOPSIS
        Canary tuzak dosyalarini ve olusturulan dizinleri kaldirir, denetim ayarini geri yukler.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "Canary tuzak dosyalari kaldiriliyor (DryRun=$isDryRun)..."

    # Guvenlik duvari cikis engelleme kuralini kaldir
    if (Get-Command Remove-NetFirewallRule -ErrorAction SilentlyContinue) {
        try {
            $fwExisting = Get-NetFirewallRule -Name 'KaanUtil_Canary_C2WebhookBlock' -ErrorAction SilentlyContinue
            if ($fwExisting) {
                if ($isDryRun) {
                    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "[DryRun] C2 ve Webhook cikis engelleme guvenlik duvari kurali kaldirilacakti."
                } else {
                    Remove-NetFirewallRule -Name 'KaanUtil_Canary_C2WebhookBlock' -ErrorAction SilentlyContinue | Out-Null
                    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "C2 ve Webhook cikis engelleme guvenlik duvari kurali kaldirildi."
                }
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "CanaryShield" -Message "Guvenlik duvari kurali kaldirilamadi: $($_.Exception.Message)"
        }
    }

    return (Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun)
}