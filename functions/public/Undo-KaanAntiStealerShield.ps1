function Undo-KaanAntiStealerShield {
    <#
    .SYNOPSIS
        Anti-Stealer Kalkanı tarafından uygulanan kayıtları ve endpoint kurallarını geri alır.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = "AntiStealer_Shield"

    Write-KaanUiLog -Level "INFO" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı geri alınıyor..."

    # Invoke-KaanAntiStealerShield'in $psLoggingValues listesi: yalniz bu degerler geri yuklenir
    $definition = @(
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'; Name = 'EnableScriptBlockLogging'; Type = 'DWord'; Value = '__ABSENT__' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging'; Name = 'EnableModuleLogging'; Type = 'DWord'; Value = '__ABSENT__' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames'; Name = '*'; Type = 'String'; Value = '__ABSENT__' }
    )
    $policyResult = Restore-KaanPolicyBundle -BundleName $bundleName -Values $definition -Defaults $definition -Component "AntiStealer" -DryRun:$isDryRun
    $hardeningResult = Undo-KaanEndpointHardening -DisableLsaProtection -IncludeExclusions -DryRun:$isDryRun

    $overall = $policyResult -and $hardeningResult
    if ($overall) {
        Write-KaanUiLog -Level "SUCCESS" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı başarıyla geri alındı."
    } else {
        Write-KaanUiLog -Level "WARN" -Component "AntiStealer" -Message "Anti-Stealer Kalkanı geri alma kısmen tamamlandı."
    }

    return $overall
}