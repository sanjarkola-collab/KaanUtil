function Undo-KaanLolbasShield {
    <#
    .SYNOPSIS
        LOLBAS ve Windows Script Host ayarlarini varsayilana dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruluyor..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "[DryRun] LolbasShield geri alinacak."
        return $true
    }

    if (Get-Command -Name 'Restore-KaanPolicyBundle' -ErrorAction SilentlyContinue) {
        $defaults = @(
            @{ Path = "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"; Name = "Enabled"; Type = "DWord"; Value = "__ABSENT__" },
            @{ Path = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings"; Name = "Enabled"; Type = "DWord"; Value = "__ABSENT__" },
            @{ Path = "HKCU:\Software\Microsoft\Windows Script Host\Settings"; Name = "Enabled"; Type = "DWord"; Value = "__ABSENT__" }
        )

        $result = Restore-KaanPolicyBundle -BundleName "LolbasShield" -Defaults $defaults -Component "LolbasShield" -DryRun:$isDryRun
        if ($result -is [bool] -and -not $result) {
            Write-KaanUiLog -Level "ERROR" -Component "LolbasShield" -Message "LOLBAS ayarlari geri alinamadi; ayrinti icin gunluge bakin."
            return $false
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruldu."
        return $true
    }

    $targets = @(
        @{ Path = "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"; Name = "Enabled" },
        @{ Path = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings"; Name = "Enabled" },
        @{ Path = "HKCU:\Software\Microsoft\Windows Script Host\Settings"; Name = "Enabled" }
    )

    $ok = $true
    foreach ($t in $targets) {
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
