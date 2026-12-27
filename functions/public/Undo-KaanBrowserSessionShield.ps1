function Undo-KaanBrowserSessionShield {
    <#
    .SYNOPSIS
        Tarayici oturum ve App-Bound Encryption kalkani tarafindan uygulanan kayitlari geri alir.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = "Browser_SessionShield"

    Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "Tarayici oturum kalkani ilkeleri geri aliniyor..."

    $defaults = @(
        @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Name = "ApplicationBoundEncryptionEnabled"; Type = "DWord"; Value = '__ABSENT__' },
        @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Name = "ApplicationBoundEncryptionEnabled"; Type = "DWord"; Value = '__ABSENT__' },
        @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Name = "ApplicationBoundEncryptionEnabled"; Type = "DWord"; Value = '__ABSENT__' }
    )

    $result = Restore-KaanPolicyBundle -BundleName $bundleName -Defaults $defaults -Component "BrowserShield" -DryRun:$isDryRun
    # -Harden also rewrote browser shortcuts; their original arguments are on record
    if (-not (Restore-KaanBrowserShortcutArguments -DryRun:$isDryRun)) { $result = $false }
    if ($result) {
        Write-KaanUiLog -Level "SUCCESS" -Component "BrowserShield" -Message "Tarayici oturum kalkani ilkeleri basariyla geri alindi."
    } else {
        Write-KaanUiLog -Level "WARN" -Component "BrowserShield" -Message "Tarayici oturum kalkani ilkeleri kismen geri alindi."
    }

    return [bool]$result
}