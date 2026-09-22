function Undo-KaanAntiStealerShield {
    <#
    .SYNOPSIS
        Anti-Stealer Kalkanı tarafından uygulanan kayıtları ve endpoint kurallarını geri alır.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = "AntiStealer_Shield"

    Write-KaanUiLog -Level "INFO" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı geri alınıyor..."

    $policyResult = Restore-KaanPolicyBundle -BundleName $bundleName -Component "AntiStealer" -DryRun:$isDryRun
    $hardeningResult = Undo-KaanEndpointHardening -DisableLsaProtection -DryRun:$isDryRun

    $overall = $policyResult -and $hardeningResult
    if ($overall) {
        Write-KaanUiLog -Level "SUCCESS" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı başarıyla geri alındı."
    } else {
        Write-KaanUiLog -Level "WARN" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı geri alma kısmen tamamlandı."
    }

    return $overall
}