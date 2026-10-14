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

    # A removal that failed was swallowed and the undo still reported success
    $ok = $true
    foreach ($t in $targets) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "[DryRun] $($t.Path) -> $($t.Name) kaldirilacak."
            continue
        }

        try {
            if ((Test-Path -LiteralPath $t.Path) -and $null -ne (Get-ItemProperty -LiteralPath $t.Path -Name $t.Name -ErrorAction SilentlyContinue)) {
                Remove-ItemProperty -LiteralPath $t.Path -Name $t.Name -Force -ErrorAction Stop
            }
        } catch {
            $ok = $false
            Write-KaanUiLog -Level "ERROR" -Component "LolbasShield" -Message "Kaldirilamadi ($($t.Path)\$($t.Name)): $($_.Exception.Message)"
        }
    }

    if ($ok) {
        Write-KaanUiLog -Level "SUCCESS" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruldu."
    }
    return $ok
}
