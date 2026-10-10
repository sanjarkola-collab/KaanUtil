function Undo-KaanLolbasShield {
    <#
    .SYNOPSIS
        LOLBAS ve Windows Script Host ayarlarini varsayilana dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruluyor..."

    $targets = @(
        @{ Path = "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"; Name = "Enabled" },
        @{ Path = "HKCU:\Software\Microsoft\Windows Script Host\Settings"; Name = "Enabled" }
    )

    foreach ($t in $targets) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "[DryRun] $($t.Path) -> $($t.Name) kaldirilacak."
            continue
        }

        if (Test-Path -LiteralPath $t.Path) {
            Remove-ItemProperty -LiteralPath $t.Path -Name $t.Name -ErrorAction SilentlyContinue
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruldu."
    return $true
}
