function Clear-KaanNonNextDns {
    <#
    .SYNOPSIS
        NextDNS disindaki tum yabanci DoH ve DNS sunucularini Windows ve ag bagdastiricilarindan temizler.
    .DESCRIPTION
        Windows DoH tablosundan (1.1.1.1, 8.8.8.8, 9.9.9.9 vb.) ve bagdastirici DNS ayarlarindan
        NextDNS harici tum adresleri siler; yalnizca NextDNS sunucularini birakir.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$ProfileId = $env:KAANUTIL_NEXTDNS_PROFILE_ID,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "Yabanci DNS/DoH sunuculari taranip temizleniyor (Yalnizca NextDNS tutulacak)..."

    $nextDnsIps = New-Object System.Collections.Generic.List[string]
    foreach ($ip in @("45.90.28.0", "45.90.30.0")) { $nextDnsIps.Add($ip) }
    if (-not [string]::IsNullOrWhiteSpace($ProfileId) -and $ProfileId -match '^[0-9a-fA-F]{1,32}$') {
        $hextets = @()
        $remaining = $ProfileId
        while ($remaining.Length -gt 4) {
            $hextets = @($remaining.Substring($remaining.Length - 4)) + $hextets
            $remaining = $remaining.Substring(0, $remaining.Length - 4)
        }
        if ($remaining.Length -gt 0) { $hextets = @($remaining) + $hextets }
        $profileHextets = ($hextets -join ':')
        $nextDnsIps.Add("2a07:a8c0::$profileHextets")
        $nextDnsIps.Add("2a07:a8c1::$profileHextets")
    }
    $foreignPurged = 0

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "[DryRun] 1.1.1.1, 8.8.8.8, 9.9.9.9 gibi yabanci DoH ve DNS kayitlari temizlenecek."
        return $true
    }

    try {
        # 1. DoH sunucu tablosunu tara ve yabancilari kaldir
        if (Get-Command "Get-DnsClientDohServerAddress" -ErrorAction SilentlyContinue) {
            $currentDoh = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue)
            foreach ($entry in $currentDoh) {
                if ($entry.ServerAddress -notin $nextDnsIps -and $entry.DohTemplate -notlike "*nextdns.io*") {
                    try {
                        Remove-DnsClientDohServerAddress -ServerAddress $entry.ServerAddress -Confirm:$false -ErrorAction SilentlyContinue
                        $foreignPurged++
                        Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "Yabanci DoH kaydi silindi: $($entry.ServerAddress) ($($entry.DohTemplate))"
                    } catch {
                        Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "DoH kaydi silinemedi: $($entry.ServerAddress): $($_.Exception.Message)"
                    }
                }
            }
        }

        # 2. Etkin bagdastiricilardaki yabanci DNS adreslerini temizle / NextDNS'e esitle
        $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
        $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Up" -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
        foreach ($adapter in $adapters) {
            $currentServers = @(Get-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
            $hasForeign = $false
            foreach ($srv in $currentServers) {
                if ($srv -notin $nextDnsIps) { $hasForeign = $true; break }
            }
            if ($hasForeign) {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ServerAddresses @("45.90.28.0", "45.90.30.0") -ErrorAction SilentlyContinue
                Write-KaanUiLog -Level "SUCCESS" -Component "DNS" -Message "$($adapter.Name) uzerindeki yabanci DNS temizlendi ve NextDNS adresleri atandi."
            }
        }

        Clear-DnsClientCache -ErrorAction SilentlyContinue
        Write-KaanUiLog -Level "SUCCESS" -Component "DNS" -Message "Yabanci DNS temizligi tamamlandi. Silinen DoH kaydi: $foreignPurged."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Yabanci DNS temizleme hatasi: $($_.Exception.Message)"
        return $false
    }
}
