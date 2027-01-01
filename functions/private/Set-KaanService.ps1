function Set-KaanService {
    <#
    .SYNOPSIS
        Windows servisinin başlangıç türünü güvenli ve DryRun korumalı şekilde ayarlar.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet("Automatic", "AutomaticDelayedStart", "Manual", "Disabled")]
        [string]$StartupType,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    try {
        $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if ($null -eq $svc) {
            Write-KaanUiLog -Level "WARN" -Component "Service" -Message "Servis bulunamadı: $Name (atlanıyor)"
            return $false
        }

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Service" -Message "[DryRun] Servis ayarlanacak: $Name -> $StartupType"
            return $true
        }

        if (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartupType -eq "AutomaticDelayedStart")) {
            Set-Service -Name $Name -StartupType Automatic -ErrorAction Stop
            $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
            if (Test-Path -LiteralPath $svcRegPath) {
                Set-ItemProperty -LiteralPath $svcRegPath -Name "DelayedAutoStart" -Type DWord -Value 1 -Force -ErrorAction Stop
            } else {
                $scExe = Join-Path $env:SystemRoot 'System32\sc.exe'
                & $scExe config $Name start= delayed-auto | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "sc.exe config failed ($LASTEXITCODE)" }
            }
        } else {
            Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
            if (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartupType -eq "Automatic")) {
                $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
                if (Test-Path -LiteralPath $svcRegPath) {
                    try {
                        Set-ItemProperty -LiteralPath $svcRegPath -Name "DelayedAutoStart" -Type DWord -Value 0 -Force -ErrorAction Stop
                    } catch {
                        Write-KaanUiLog -Level "WARN" -Component "Service" -Message "DelayedAutoStart sifirlanamadi ($Name): $($_.Exception.Message)"
                    }
                }
            }
        }
        if ($StartupType -eq "Disabled" -and $svc.Status -eq "Running") {
            try {
                Stop-Service -Name $Name -Force -ErrorAction Stop
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Service" -Message "Servis devre disi birakildi ancak durdurulamadi ($Name): $($_.Exception.Message)"
            }
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "Service" -Message "Servis yapılandırıldı: $Name -> $StartupType"
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Service" -Message "Servis ayarlama hatası ($Name): $($_.Exception.Message)"
        return $false
    }
}
