function Set-WinUtilDNS {
    <#

    .SYNOPSIS
        Sets the DNS of all interfaces that are in the "Up" state. It will lookup the values from the DNS.Json file

    .PARAMETER DNSProvider
        The DNS provider to set the DNS server to

    .EXAMPLE
        Set-WinUtilDNS -DNSProvider "google"

    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param($DNSProvider)

    if($DNSProvider -eq "Default") {
        Write-WinUtilLog -Component "DNS" -Message "DNS provider is Default; no DNS changes applied."
        return $true
    }

    # The tweak engine guards each tweak, but the DNS step of "Tweakleri Uygula" comes here
    # directly; without this it rewrote every adapter's DNS with the DryRun switch on
    if (Test-KaanDryRunBlocked -Action "DNS: $DNSProvider" -Detail "etkin baglantilarin DNS'i $DNSProvider yapilacak") {
        return $true
    }

    if ($DNSProvider -in @("NextDNS_DoH", "NextDNS")) {
        if (Get-Command -Name 'Set-KaanNextDnsDoH' -ErrorAction SilentlyContinue) {
            $nextRes = Set-KaanNextDnsDoH -Provider "NextDNS" -DoHPolicy 2 -AllowFallbackToUdp $true -SaveState
            return [bool]($nextRes -eq $true)
        }
        Write-WinUtilLog -Level "ERROR" -Component "DNS" -Message "Set-KaanNextDnsDoH fonksiyonu bulunamadi."
        return $false
    }

    if ($DNSProvider -eq "NextDNS_CLI") {
        if (Get-Command -Name 'Set-KaanNextDnsCliConfig' -ErrorAction SilentlyContinue) {
            $cliRes = Set-KaanNextDnsCliConfig
            return [bool]($cliRes -eq $true)
        }
        Write-WinUtilLog -Level "ERROR" -Component "DNS" -Message "Set-KaanNextDnsCliConfig fonksiyonu bulunamadi."
        return $false
    }

    try {
        $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
        $Adapters = @(Get-NetAdapter | Where-Object { $_.Status -eq "Up" -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
        Write-Host "Ensuring DNS is set to $DNSProvider on the following interfaces:"
        Write-Host $($Adapters | Out-String)
        Write-WinUtilLog -Component "DNS" -Message "Setting DNS provider to $DNSProvider for $(@($Adapters).Count) active adapter(s)."

        if($DNSProvider -ne "DHCP") {
            $dns = $sync.configs.dns.$DNSProvider
            if($null -eq $dns) {
                Write-Warning "DNS provider $DNSProvider was not found in configuration."
                Write-WinUtilLog -Level "ERROR" -Component "DNS" -Message "DNS provider $DNSProvider was not found in configuration."
                return $false
            }
        }

        $isDohOnly = $false
        $primaryDohTemplate = ''
        $secondaryDohTemplate = ''
        if ($DNSProvider -ne "DHCP") {
            $isDohOnly = ($null -ne $dns.PSObject.Properties['DohOnly']) -and ([bool]$dns.DohOnly)
            if ($null -ne $dns.PSObject.Properties['DohTemplate']) {
                $primaryDohTemplate = [string]$dns.DohTemplate
            }
            if ($null -ne $dns.PSObject.Properties['SecondaryDohTemplate']) {
                $secondaryDohTemplate = [string]$dns.SecondaryDohTemplate
            }
        }

        $dohSupported = [bool](Get-Command Add-DnsClientDohServerAddress -ErrorAction SilentlyContinue)
        if ($isDohOnly -and -not $dohSupported) {
            Write-Warning "DNS provider $DNSProvider requires DNS over HTTPS, which is not supported on this system."
            Write-WinUtilLog -Level "ERROR" -Component "DNS" -Message "DNS provider $DNSProvider requires DNS over HTTPS, which is not supported on this system."
            return $false
        }

        $dnscacheBase = "HKLM:\System\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"

        Foreach ($Adapter in $Adapters) {
            $interfaceParams = "$dnscacheBase\$($Adapter.InterfaceGuid)"

            $ipv6Enabled = $true
            if (Get-Command -Name 'Get-NetAdapterBinding' -ErrorAction SilentlyContinue) {
                try {
                    $binding = Get-NetAdapterBinding -Name $Adapter.Name -ComponentID 'ms_tcpip6' -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($null -ne $binding -and $binding.Enabled -eq $false) {
                        $ipv6Enabled = $false
                    }
                } catch {
                    $ipv6Enabled = $true
                }
            }

            if($DNSProvider -eq "DHCP") {
                Write-WinUtilLog -Component "DNS" -Message "Resetting DNS to DHCP on adapter $($Adapter.Name) (ifIndex: $($Adapter.ifIndex))."
                Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ResetServerAddresses
                netsh interface ip set dnsservers name="$($Adapter.Name)" source=dhcp
                if ($ipv6Enabled) {
                    try {
                        netsh interface ipv6 set dnsservers name="$($Adapter.Name)" source=dhcp
                    } catch {
                        Write-WinUtilLog -Level "WARN" -Component "DNS" -Message "IPv6 DHCP sifirlama $($Adapter.Name) bagdastiricisinda atlandi: $($_.Exception.Message)"
                    }
                } else {
                    Write-WinUtilLog -Level "INFO" -Component "DNS" -Message "IPv6 DHCP sifirlama $($Adapter.Name) bagdastiricisinda atlandi (ms_tcpip6 devre disi)."
                }

                $dohInterfaceSettings = "$interfaceParams\DohInterfaceSettings"
                if (Test-Path $dohInterfaceSettings) {
                    if ($dohSupported) {
                        $dohServerAddresses = @(
                            Get-ChildItem -Path "$dohInterfaceSettings\Doh" -ErrorAction SilentlyContinue
                            Get-ChildItem -Path "$dohInterfaceSettings\Doh6" -ErrorAction SilentlyContinue
                        ) | Select-Object -ExpandProperty PSChildName -Unique

                        foreach ($ip in $dohServerAddresses) {
                            if (Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue) {
                                try {
                                    Write-WinUtilLog -Component "DNS" -Message "Removing DoH registration for $ip."
                                    Remove-DnsClientDohServerAddress -ServerAddress $ip -Confirm:$false -ErrorAction Stop
                                } catch {
                                    Write-WinUtilLog -Level "WARN" -Component "DNS" -Message "DoH kaydi ($ip) kaldirilamadi (yerlesik sunucu olabilir): $($_.Exception.Message)"
                                }
                            }
                        }
                    }

                    Remove-Item -Path $dohInterfaceSettings -Recurse -Force -ErrorAction SilentlyContinue
                }
            } else {
                $ipv4Addresses = @(@($dns.Primary, $dns.Secondary) | Where-Object { $_ })
                $ipv6Addresses = @(@($dns.Primary6, $dns.Secondary6) | Where-Object { $_ })

                if ($dohSupported -and -not [string]::IsNullOrWhiteSpace($primaryDohTemplate)) {
                    try {
                        $rawIps = if ($ipv6Enabled) {
                            @($dns.Primary, $dns.Secondary, $dns.Primary6, $dns.Secondary6)
                        } else {
                            @($dns.Primary, $dns.Secondary)
                        }
                        $ips = @($rawIps | Where-Object { $_ })
                        foreach ($ip in $ips) {
                            $isIpv6Addr = $ip.Contains(':')
                            $dohTemplate = if (-not [string]::IsNullOrWhiteSpace($secondaryDohTemplate) -and @($dns.Secondary, $dns.Secondary6) -contains $ip) {
                                $secondaryDohTemplate
                            } else {
                                $primaryDohTemplate
                            }
                            try {
                                $existing = Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue
                                if ($existing) {
                                    Set-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $dohTemplate -AllowFallbackToUdp $false -AutoUpgrade $true -ErrorAction Stop
                                } else {
                                    Write-WinUtilLog -Component "DNS" -Message "Registering DoH template for $ip."
                                    Add-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $dohTemplate -AllowFallbackToUdp $false -AutoUpgrade $true -ErrorAction Stop
                                }

                                $leaf = if ($isIpv6Addr) { 'Doh6' } else { 'Doh' }
                                $regPath = "$interfaceParams\DohInterfaceSettings\$leaf\$ip"

                                if (-not (Test-Path $regPath)) {
                                    New-Item -Path $regPath -Force -ErrorAction Stop | Out-Null
                                }
                                New-ItemProperty -Path $regPath -Name "DohFlags" -Value 1 -PropertyType QWord -Force -ErrorAction Stop | Out-Null
                            } catch {
                                if ($isIpv6Addr) {
                                    Write-WinUtilLog -Level "WARN" -Component "DNS" -Message "IPv6 DoH kaydi ($ip) atlandi: $($_.Exception.Message)"
                                } else {
                                    throw
                                }
                            }
                        }
                    } catch {
                        if ($isDohOnly) {
                            throw
                        }

                        Write-Warning "DNS over HTTPS setup for provider $DNSProvider failed; continuing with plain DNS."
                        Write-WinUtilLog -Level "WARN" -Component "DNS" -Message "DNS over HTTPS setup for provider $DNSProvider failed; continuing with plain DNS: $($psitem.Exception.Message)"
                    }
                }

                Write-WinUtilLog -Component "DNS" -Message "Setting IPv4 DNS on adapter $($Adapter.Name) (ifIndex: $($Adapter.ifIndex)) to $($dns.Primary), $($dns.Secondary)."
                Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ServerAddresses $ipv4Addresses -ErrorAction Stop
                if ($ipv6Enabled -and $ipv6Addresses.Count -gt 0) {
                    try {
                        Write-WinUtilLog -Component "DNS" -Message "Setting IPv6 DNS on adapter $($Adapter.Name) (ifIndex: $($Adapter.ifIndex)) to $($dns.Primary6), $($dns.Secondary6)."
                        Set-DnsClientServerAddress -InterfaceIndex $Adapter.ifIndex -ServerAddresses $ipv6Addresses -ErrorAction Stop
                    } catch {
                        Write-WinUtilLog -Level "WARN" -Component "DNS" -Message "IPv6 DNS ayari $($Adapter.Name) bagdastiricisinda atlandi: $($_.Exception.Message)"
                    }
                } elseif ($ipv6Enabled -and $ipv6Addresses.Count -eq 0) {
                    try {
                        Write-WinUtilLog -Level "INFO" -Component "DNS" -Message "Saglayici IPv6 adresi icermiyor; $($Adapter.Name) IPv6 DNS DHCP'ye sifirlaniyor."
                        & netsh interface ipv6 set dnsservers "name=$($Adapter.Name)" source=dhcp | Out-Null
                    } catch {
                        Write-WinUtilLog -Level "WARN" -Component "DNS" -Message "IPv6 DNS sifirlanamadi ($($Adapter.Name)): $($_.Exception.Message)"
                    }
                } else {
                    Write-WinUtilLog -Level "INFO" -Component "DNS" -Message "IPv6 DNS ayari $($Adapter.Name) bagdastiricisinda atlandi (ms_tcpip6 devre disi)."
                }
            }
        }
        if ($DNSProvider -ne "DHCP" -and $dohSupported -and -not [string]::IsNullOrWhiteSpace($primaryDohTemplate)) {
            Clear-DnsClientCache
        }
        Write-WinUtilLog -Component "DNS" -Message "DNS provider change completed: $DNSProvider"
        return $true
    } catch {
        Write-Warning "DNS provider $DNSProvider was not completed because an error occurred."
        Write-Warning $psitem.Exception.Message
        Write-WinUtilLog -Level "ERROR" -Component "DNS" -Message "DNS provider $DNSProvider was not completed: $($psitem.Exception.Message)"
        return $false
    }
}
