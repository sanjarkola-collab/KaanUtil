function Reset-KaanDnsDhcp {
    <#
    .SYNOPSIS
        Etkin fiziksel ag bagdastiricilarinin DNS sunucu adreslerini DHCP moduna sifirlar.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "     DNS AYARLARINI SIFIRLAMA (OTOMATIK DHCP MODU)                  " -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan

    if ($isDryRun) {
        Write-Host "[DryRun] Etkin fiziksel bagdastiricilarin DNS sunucu adresleri DHCP'ye dondurulecek ve DoH/siki ilke kayitlari temizlenecek." -ForegroundColor Yellow
        return $true
    }

    try {
        $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
        if ($adapters.Count -eq 0) {
            Write-Warning "Etkin fiziksel ag bagdastiricisi bulunamadi; sistem degistirilmedi."
            return $false
        }
        $success = $true
        $dnscacheBase = "HKLM:\System\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"
        foreach ($adapter in $adapters) {
            try {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ResetServerAddresses -ErrorAction Stop
                if ($adapter.InterfaceGuid) {
                    $guidStr = ([guid]$adapter.InterfaceGuid).ToString("B").ToLowerInvariant()
                    $dohIfPath = "$dnscacheBase\$guidStr\DohInterfaceSettings"
                    if (Test-Path -LiteralPath $dohIfPath) {
                        Remove-Item -LiteralPath $dohIfPath -Recurse -Force -ErrorAction SilentlyContinue
                    }
                }
                Write-Host " -> [OK] Bagdastirici DNS sifirlandi (DHCP): $($adapter.Name)" -ForegroundColor Green
            } catch {
                Write-Warning "DNS sifirlanamadi ($($adapter.Name)): $($_.Exception.Message)"
                $success = $false
            }
        }

        $dnsPolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"
        foreach ($policyEntry in @(
            @{ Path = $dnsPolicyPath; Name = "DoHPolicy" },
            @{ Path = $dnsPolicyPath; Name = "DisableSmartNameResolution" },
            @{ Path = $dnsPolicyPath; Name = "EnableMulticast" },
            @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad"; Name = "WpadOverride" }
        )) {
            if (Test-Path -LiteralPath $policyEntry.Path) {
                try {
                    Remove-ItemProperty -LiteralPath $policyEntry.Path -Name $policyEntry.Name -Force -ErrorAction SilentlyContinue
                } catch {
                    Write-KaanUiLog -Level "DEBUG" -Component "DNS" -Message "Ilke kaydi temizlenemedi ($($policyEntry.Path)\$($policyEntry.Name)): $($_.Exception.Message)"
                }
            }
        }

        Clear-DnsClientCache -ErrorAction SilentlyContinue
        Write-Host "====================================================================" -ForegroundColor Cyan
        Write-Host " [DNS] Etkin fiziksel bagdastiricilar DHCP'ye donduruldu ve DoH/siki ilke kayitlari temizlendi." -ForegroundColor Green
        Write-Host "====================================================================`n" -ForegroundColor Cyan
        return $success
    } catch {
        Write-Error "DNS sifirlama hatasi: $($_.Exception.Message)"
        return $false
    }
}
