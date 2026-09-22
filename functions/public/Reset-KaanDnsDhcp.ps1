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
        Write-Host "[DryRun] Etkin fiziksel bagdastiricilarin yalniz DNS sunucu adresleri DHCP'ye dondurulecek; DoH ve ilke kayitlari degistirilmeyecek." -ForegroundColor Yellow
        return $true
    }

    try {
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
        if ($adapters.Count -eq 0) {
            Write-Warning "Etkin fiziksel ag bagdastiricisi bulunamadi; sistem degistirilmedi."
            return $false
        }
        $success = $true
        foreach ($adapter in $adapters) {
            try {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ResetServerAddresses -ErrorAction Stop
                Write-Host " -> [OK] Bagdastirici DNS sifirlandi (DHCP): $($adapter.Name)" -ForegroundColor Green
            } catch {
                Write-Warning "DNS sifirlanamadi ($($adapter.Name)): $($_.Exception.Message)"
                $success = $false
            }
        }
        Clear-DnsClientCache -ErrorAction SilentlyContinue
        Write-Host "====================================================================" -ForegroundColor Cyan
        Write-Host " [DNS] Etkin fiziksel bagdastiricilarin DNS sunucu adresleri DHCP'ye donduruldu. DoH ve ilke kayitlari degistirilmedi." -ForegroundColor Green
        Write-Host "====================================================================`n" -ForegroundColor Cyan
        return $success
    } catch {
        Write-Error "DNS sifirlama hatasi: $($_.Exception.Message)"
        return $false
    }
}
