function Set-KaanCloudflareDoH {
    <#
    .SYNOPSIS
        Cloudflare (1.1.1.1) DoH (DNS-over-HTTPS) ve IPv4/IPv6 yapilandirmasini Windows uzerinde kurar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [bool]$AllowFallbackToUdp = $true,
        [switch]$SaveState,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $dohTemplate = "https://cloudflare-dns.com/dns-query"
    $primary4 = "1.1.1.1"
    $secondary4 = "1.0.0.1"
    $primary6 = "2606:4700:4700::1111"
    $secondary6 = "2606:4700:4700::1001"

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "     CLOUDFLARE DoH ULTRA HIZLI GIZLILIK MOTORU (1.1.1.1)            " -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
    Write-Host "[Cloudflare] DoH Sablonu: $dohTemplate" -ForegroundColor Yellow
    Write-Host "[Cloudflare] IPv4 Adresleri: $primary4, $secondary4" -ForegroundColor Yellow
    Write-Host "[Cloudflare] IPv6 Adresleri: $primary6, $secondary6" -ForegroundColor Yellow

    if ($isDryRun) {
        Write-Host "[DryRun] Cloudflare DoH ayarlari simule edildi." -ForegroundColor Yellow
        return $true
    }

    try {
        # Adapters first: with none up the DoH registrations below would already be changed
        # while the function reports failure (half an apply)
        $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
        $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
        if ($adapters.Count -eq 0) {
            Write-Warning "Etkin fiziksel ag bagdastiricisi bulunamadi; Cloudflare DNS hicbir bagdastiriciya atanmadi."
            return $false
        }

        $allDnsIps = @($primary4, $secondary4, $primary6, $secondary6)
        if ($SaveState) {
            # The record is the state before the FIRST change: a repeat apply must not overwrite it
            $statePath = Get-KaanDnsStatePath
            if (Test-Path -LiteralPath $statePath -PathType Leaf) {
                Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "Mevcut DNS geri alma kaydi korunuyor (ilk degisiklik oncesi durum)."
            } else {
                $saved = Save-KaanDnsState -Adapters $adapters -DohServerAddresses $allDnsIps -ConfigureBrowsers $false -IncludeStrictNoLeak $false
                if ($saved -is [bool] -and -not $saved) {
                    Write-Warning "Onceki DNS durumu guvenle kaydedilemedigi icin Cloudflare ayarlari uygulanmadi."
                    return $false
                }
            }
        }

        # -ErrorAction Stop inside each try: with SilentlyContinue a refused write still printed
        # [OK] and the function reported success with nothing applied
        $failures = 0
        $dohCmd = Get-Command "Add-DnsClientDohServerAddress" -ErrorAction SilentlyContinue
        if ($dohCmd) {
            foreach ($ip in $allDnsIps) {
                try {
                    $existing = Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue
                    if ($null -ne $existing) {
                        Set-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $dohTemplate -AllowFallbackToUdp $AllowFallbackToUdp -AutoUpgrade $true -ErrorAction Stop
                    } else {
                        Add-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $dohTemplate -AllowFallbackToUdp $AllowFallbackToUdp -AutoUpgrade $true -ErrorAction Stop
                    }
                    Write-Host " -> [OK] Windows DoH Sablonu Tanitildi: $ip -> $dohTemplate" -ForegroundColor Green
                } catch {
                    $failures++
                    Write-Warning "DoH kaydi eklenemedi ($ip): $($_.Exception.Message)"
                }
            }
        }

        if (-not $dohCmd) {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Bu Windows surumunde sistem DoH desteklenmiyor; Cloudflare yalnizca duz (sifresiz) DNS olarak atanacak."
        }

        $dnscacheBase = "HKLM:\System\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"
        foreach ($adapter in $adapters) {
            try {
                $dnsServers = @($primary4, $secondary4, $primary6, $secondary6)
                Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ServerAddresses $dnsServers -ErrorAction Stop
                if ($dohCmd -and $adapter.InterfaceGuid) {
                    $guidStr = ([guid]$adapter.InterfaceGuid).ToString("B").ToLowerInvariant()
                    $ifaceParams = "$dnscacheBase\$guidStr"
                    foreach ($ip in $allDnsIps) {
                        $leaf = if ($ip.Contains(':')) { 'Doh6' } else { 'Doh' }
                        $regPath = "$ifaceParams\DohInterfaceSettings\$leaf\$ip"
                        if (-not (Test-Path -LiteralPath $regPath)) {
                            New-Item -Path $regPath -Force -ErrorAction Stop | Out-Null
                        }
                        New-ItemProperty -Path $regPath -Name "DohFlags" -Value 1 -PropertyType QWord -Force -ErrorAction Stop | Out-Null
                    }
                }
                Write-Host " -> [OK] Ag Bagdastiricisina Cloudflare Atandi: $($adapter.Name) ($($adapter.InterfaceDescription))" -ForegroundColor Green
            } catch {
                $failures++
                Write-Warning "Bagdastirici DNS atanamadi ($($adapter.Name)): $($_.Exception.Message)"
            }
        }

        Clear-DnsClientCache -ErrorAction SilentlyContinue
        if ($failures -gt 0) {
            Write-Warning "Cloudflare DoH yapilandirmasi tamamlanamadi: $failures adim basarisiz."
            return $false
        }
        Write-Host "====================================================================" -ForegroundColor Cyan
        Write-Host " [Cloudflare] Kurulum Basarili! 1.1.1.1 ile DoH Aktiflestirildi!" -ForegroundColor Green
        Write-Host "====================================================================`n" -ForegroundColor Cyan
        return $true
    } catch {
        Write-Error "Cloudflare yapilandirma hatasi: $($_.Exception.Message)"
        return $false
    }
}
