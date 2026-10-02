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
    return (Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun)
}