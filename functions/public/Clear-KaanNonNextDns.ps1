function Clear-KaanNonNextDns {
    <#
    .SYNOPSIS
        NextDNS disindaki tum yabanci DoH ve DNS sunucularini Windows ve ag bagdastiricilarindan temizler.
    .DESCRIPTION
        Windows DoH tablosundan (1.1.1.1, 8.8.8.8, 9.9.9.9 vb.) ve bagdastirici DNS ayarlarindan
        NextDNS harici tum adresleri siler; yalnizca NextDNS sunucularini birakir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [AllowEmptyString()][string]$ProfileId = $env:KAANUTIL_NEXTDNS_PROFILE_ID,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($ProfileId) -and -not $PSBoundParameters.ContainsKey('ProfileId') -and (Get-Command -Name 'Get-KaanNextDnsConfig' -ErrorAction SilentlyContinue)) {
        $savedNextDns = Get-KaanNextDnsConfig
        if ($null -ne $savedNextDns -and -not [string]::IsNullOrWhiteSpace([string]$savedNextDns.ProfileId)) {
            $ProfileId = [string]$savedNextDns.ProfileId
        }
    }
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
        # 1. DoH sunucu tablosunu tara: yerlesik Windows sunucularinda AutoUpgrade'i kapat, ozel yabancilari sil
        $builtInWellKnownIps = @(
            "1.1.1.1", "1.0.0.1", "2606:4700:4700::1111", "2606:4700:4700::1001",
            "8.8.8.8", "8.8.4.4", "2001:4860:4860::8888", "2001:4860:4860::8844",
            "9.9.9.9", "149.112.112.112", "2620:fe::fe", "2620:fe::9"
        )
        if (Get-Command "Get-DnsClientDohServerAddress" -ErrorAction SilentlyContinue) {
            $currentDoh = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue)
            foreach ($entry in $currentDoh) {
                if ($entry.ServerAddress -notin $nextDnsIps -and $entry.DohTemplate -notlike "*nextdns.io*") {
                    try {
                        if ($builtInWellKnownIps -contains $entry.ServerAddress) {
                            if ($entry.AutoUpgrade -eq $true) {
                                Set-DnsClientDohServerAddress -ServerAddress $entry.ServerAddress -DohTemplate $entry.DohTemplate -AllowFallbackToUdp $true -AutoUpgrade $false -ErrorAction SilentlyContinue
                                $foreignPurged++
                                Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "Yerlesik DoH kaydinda AutoUpgrade kapatildi: $($entry.ServerAddress)"
                            }
                        } else {
                            Remove-DnsClientDohServerAddress -ServerAddress $entry.ServerAddress -Confirm:$false -ErrorAction SilentlyContinue
                            $foreignPurged++
                            Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "Yabanci ozel DoH kaydi silindi: $($entry.ServerAddress) ($($entry.DohTemplate))"
                        }
                    } catch {
                        Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "DoH kaydi guncellenemedi/silinemedi: $($entry.ServerAddress): $($_.Exception.Message)"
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

            $currentV6 = @(Get-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
            $foreignV6 = @($currentV6 | Where-Object { $_ -and ($_ -notin $nextDnsIps) -and ($_ -ne '::1') -and ($_ -notmatch '^fec0:') })
            if ($foreignV6.Count -gt 0) {
                $nextDnsV6 = @($nextDnsIps | Where-Object { $_.Contains(':') })
                if ($nextDnsV6.Count -gt 0) {
                    Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ServerAddresses $nextDnsV6 -ErrorAction SilentlyContinue
                    Write-KaanUiLog -Level "SUCCESS" -Component "DNS" -Message "$($adapter.Name) uzerindeki yabanci IPv6 DNS temizlendi ve NextDNS IPv6 atandi."
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "$($adapter.Name) uzerinde NextDNS disi IPv6 DNS algilandi ($($foreignV6 -join ', ')); IPv6 sizintisini onlemek icin Profil ID tanimlayin."
                }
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
