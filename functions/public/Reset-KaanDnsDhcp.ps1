function Reset-KaanDnsDhcp {
    <#
    .SYNOPSIS
        Etkin fiziksel ag bagdastiricilarinin DNS sunucu adreslerini DHCP moduna sifirlar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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

        $stateFile = if (Get-Command -Name 'Get-KaanDnsStatePath' -ErrorAction SilentlyContinue) { Get-KaanDnsStatePath } else { $null }
        $hadStateFile = ($stateFile -and (Test-Path -LiteralPath $stateFile -PathType Leaf))
        $restoredState = $false
        if ($hadStateFile -and (Get-Command -Name 'Restore-KaanDnsState' -ErrorAction SilentlyContinue)) {
            $restoredState = [bool](Restore-KaanDnsState -DryRun:$false)
            if (-not $restoredState) {
                Write-Warning "Kaydedilmis onceki DNS durumu tam geri yuklenemedi; yedek dosyasi korunuyor."
                $success = $false
            }
        }

        if (-not $hadStateFile -or -not $restoredState) {
            $dnsPolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"
            foreach ($policyEntry in @(
                @{ Path = $dnsPolicyPath; Name = "DoHPolicy" },
                @{ Path = $dnsPolicyPath; Name = "DisableSmartNameResolution" },
                @{ Path = $dnsPolicyPath; Name = "EnableMulticast" },
                @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad"; Name = "WpadOverride" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Name = "DnsOverHttpsMode" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Name = "DnsOverHttpsTemplates" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Name = "DnsOverHttpsMode" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Name = "DnsOverHttpsTemplates" },
                @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Name = "DnsOverHttpsMode" },
                @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Name = "DnsOverHttpsTemplates" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"; Name = "Enabled" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"; Name = "ProviderURL" },
                @{ Path = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"; Name = "Locked" }
            )) {
                if (Test-Path -LiteralPath $policyEntry.Path) {
                    try {
                        Remove-ItemProperty -LiteralPath $policyEntry.Path -Name $policyEntry.Name -Force -ErrorAction SilentlyContinue
                    } catch {
                        Write-KaanUiLog -Level "DEBUG" -Component "DNS" -Message "Ilke kaydi temizlenemedi ($($policyEntry.Path)\$($policyEntry.Name)): $($_.Exception.Message)"
                    }
                }
            }
        }

        if (-not $restoredState -and (Get-Command -Name 'Remove-DnsClientDohServerAddress' -ErrorAction SilentlyContinue) -and (Get-Command -Name 'Get-DnsClientDohServerAddress' -ErrorAction SilentlyContinue)) {
            # Yalnizca ozel NextDNS sablonlarini kaldir; Windows 11 yerlesik Cloudflare/Google/Quad9/AdGuard sablonlarini silme
            foreach ($dohEntry in @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue)) {
                $tpl = [string]$dohEntry.DohTemplate
                if ($tpl.IndexOf('dns.nextdns.io', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                    try {
                        Remove-DnsClientDohServerAddress -ServerAddress ([string]$dohEntry.ServerAddress) -ErrorAction Stop
                    } catch {
                        Write-KaanUiLog -Level "DEBUG" -Component "DNS" -Message "DoH sablonu kaldirilamadi ($($dohEntry.ServerAddress)): $($_.Exception.Message)"
                    }
                }
            }
        }

        if ($hadStateFile -and $restoredState -and (-not (Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue) -or (Test-KaanTrustedStateFile -Path $stateFile))) {
            Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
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
