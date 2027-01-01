function Set-KaanNextDnsDoH {
    <#
    .SYNOPSIS
        Cloudflare, Quad9, AdGuard veya kullanici tarafindan saglanan NextDNS adreslerini etkin fiziksel bagdastiricilara uygular.
    .DESCRIPTION
        Normal mod DoH Policy 2 ve UDP geri donusunu kullanabilir. StrictNoLeak
        yalniz acikca istendiginde ek politikalar uygular ve onceki durumu geri
        alma icin tek seferlik olarak kaydeder.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [ValidateSet("NextDNS", "Cloudflare", "Quad9", "AdGuard")][string]$Provider = "NextDNS",
        [AllowEmptyString()][ValidatePattern('(?-i)^(?:|[A-Za-z0-9_-]{1,64})$')][string]$ProfileId = $env:KAANUTIL_NEXTDNS_PROFILE_ID,
        [AllowEmptyString()][string]$DeviceName = $env:KAANUTIL_NEXTDNS_DEVICE_NAME,
        [ValidateSet(2, 3)][int]$DoHPolicy = 2,
        [bool]$AllowFallbackToUdp = $true,
        [switch]$StrictNoLeak,
        [switch]$SaveState,
        [switch]$ConfigureBrowsers,
        [switch]$PurgeStaleDns,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $shouldPurgeStaleDns = if ($PSBoundParameters.ContainsKey('PurgeStaleDns')) { [bool]$PurgeStaleDns } else { $true }
    $applyBrowserPolicies = if ($PSBoundParameters.ContainsKey('ConfigureBrowsers')) {
        [bool]$ConfigureBrowsers
    } else {
        [bool]$StrictNoLeak
    }
    $dohTemplate = $null
    $primary4 = $null
    $secondary4 = $null
    $primary6 = $null
    $secondary6 = $null

    if ($Provider -eq "NextDNS") {
        if ([string]::IsNullOrWhiteSpace($ProfileId) -and -not $PSBoundParameters.ContainsKey('ProfileId') -and (Get-Command -Name 'Get-KaanNextDnsConfig' -ErrorAction SilentlyContinue)) {
            $savedNextDns = Get-KaanNextDnsConfig
            if ($null -ne $savedNextDns -and -not [string]::IsNullOrWhiteSpace([string]$savedNextDns.ProfileId)) {
                $ProfileId = [string]$savedNextDns.ProfileId
            }
            if ([string]::IsNullOrWhiteSpace($DeviceName) -and -not $PSBoundParameters.ContainsKey('DeviceName') -and $null -ne $savedNextDns -and -not [string]::IsNullOrWhiteSpace([string]$savedNextDns.DeviceName)) {
                $DeviceName = [string]$savedNextDns.DeviceName
            }
        }
        if ([string]::IsNullOrWhiteSpace($ProfileId)) {
            $hasGuiForm = ($null -ne $sync -and $null -ne $sync.Form)
            $isUnattended = ($null -ne $sync -and $sync.Unattended -eq $true)
            $explicitEmpty = $PSBoundParameters.ContainsKey('ProfileId')
            if (-not $isDryRun -and -not $explicitEmpty -and $hasGuiForm -and -not $isUnattended -and (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue)) {
                $promptedId = Invoke-WPFUIThread -PassThru -ScriptBlock {
                    $win = New-Object System.Windows.Window
                    $win.Title = "NextDNS Profil ID"
                    $win.Width = 420
                    $win.Height = 200
                    $win.ResizeMode = [System.Windows.ResizeMode]::NoResize
                    if ($null -ne $sync -and $sync.Form -is [System.Windows.Window] -and $sync.Form.IsVisible) {
                        $win.Owner = $sync.Form
                        $win.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterOwner
                    } else {
                        $win.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterScreen
                    }
                    $pickBrush = {
                        param([string]$Key, [string]$FallbackHex)
                        if ($null -ne $sync -and $null -ne $sync.Form -and $null -ne $sync.Form.Resources) {
                            $res = $sync.Form.Resources[$Key]
                            if ($res -is [System.Windows.Media.Brush]) { return $res }
                        }
                        $b = [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($FallbackHex))
                        if ($b.CanFreeze) { $b.Freeze() }
                        return $b
                    }
                    $win.Background = & $pickBrush 'MainBackgroundColor' '#151921'
                    $win.Foreground = & $pickBrush 'MainForegroundColor' '#EDF2F7'

                    $panel = New-Object System.Windows.Controls.StackPanel
                    $panel.Margin = New-Object System.Windows.Thickness(18)
                    $lbl = New-Object System.Windows.Controls.TextBlock
                    $lbl.Text = "my.nextdns.io adresindeki NextDNS Profil ID'nizi girin (örn: a1b2c3):"
                    $lbl.TextWrapping = [System.Windows.TextWrapping]::Wrap
                    $lbl.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
                    $panel.Children.Add($lbl) | Out-Null

                    $box = New-Object System.Windows.Controls.TextBox
                    $box.Height = 32
                    $box.Padding = New-Object System.Windows.Thickness(8, 4, 8, 4)
                    $box.Background = & $pickBrush 'ComboBoxBackgroundColor' '#232B3A'
                    $box.Foreground = & $pickBrush 'MainForegroundColor' '#EDF2F7'
                    $box.BorderBrush = & $pickBrush 'CardBorderColor' '#2D3748'
                    $panel.Children.Add($box) | Out-Null

                    $btnRow = New-Object System.Windows.Controls.StackPanel
                    $btnRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
                    $btnRow.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
                    $btnRow.Margin = New-Object System.Windows.Thickness(0, 14, 0, 0)

                    $okBtn = New-Object System.Windows.Controls.Button
                    $okBtn.Content = "Uygula"
                    $okBtn.Width = 90
                    $okBtn.Height = 30
                    $okBtn.IsDefault = $true
                    $okBtn.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
                    $okBtn.Add_Click({
                        $w = [System.Windows.Window]::GetWindow($args[0])
                        if ($null -ne $w) { $w.DialogResult = $true }
                    })

                    $cancelBtn = New-Object System.Windows.Controls.Button
                    $cancelBtn.Content = "İptal"
                    $cancelBtn.Width = 80
                    $cancelBtn.Height = 30
                    $cancelBtn.IsCancel = $true
                    $cancelBtn.Add_Click({
                        $w = [System.Windows.Window]::GetWindow($args[0])
                        if ($null -ne $w) { $w.DialogResult = $false }
                    })

                    $btnRow.Children.Add($okBtn) | Out-Null
                    $btnRow.Children.Add($cancelBtn) | Out-Null
                    $panel.Children.Add($btnRow) | Out-Null
                    $win.Content = $panel
                    $box.Focus() | Out-Null

                    if ($win.ShowDialog() -eq $true -and -not [string]::IsNullOrWhiteSpace($box.Text)) {
                        return $box.Text.Trim()
                    }
                    return $null
                }
                if (-not [string]::IsNullOrWhiteSpace([string]$promptedId)) {
                    $ProfileId = [string]$promptedId
                    if ($ProfileId -cmatch '^[A-Za-z0-9_-]{1,64}$') {
                        $env:KAANUTIL_NEXTDNS_PROFILE_ID = $ProfileId
                    }
                }
            } elseif (-not $isDryRun -and -not $hasGuiForm -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
                $entered = Read-Host "  NextDNS Profil ID'nizi girin (orn: a1b2c3)"
                if (-not [string]::IsNullOrWhiteSpace($entered)) {
                    $ProfileId = $entered.Trim()
                }
            }
        }
        if ([string]::IsNullOrWhiteSpace($ProfileId)) {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "NextDNS secildi ancak Profil ID tanimli degil. -ProfileId parametresi verin veya KAANUTIL_NEXTDNS_PROFILE_ID ortam degiskenini ayarlayin."
            return $false
        }
        if ($ProfileId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Gecersiz NextDNS Profil ID: '$ProfileId'."
            return $false
        }

        $cleanDevName = if (-not [string]::IsNullOrWhiteSpace($DeviceName)) { ($DeviceName -replace '[\x00-\x1F\x7F]', '').Trim() } else { '' }
        $dohTemplate = if (-not [string]::IsNullOrWhiteSpace($cleanDevName)) {
            "https://dns.nextdns.io/$ProfileId/$([Uri]::EscapeDataString($cleanDevName))"
        } else {
            "https://dns.nextdns.io/$ProfileId"
        }
        $primary4 = "45.90.28.0"
        $secondary4 = "45.90.30.0"

        # NextDNS IPv6 adresleri PROFIL KIMLIGINI ICERIR.
        # Bicim: 2a07:a8c0::<kimlik 4'erli hextet gruplarina bolunmus>
        #   'a1b2c3'   -> 'a1:b2c3'      (2a07:a8c0::a1:b2c3)
        #   'abcdef12' -> 'abcd:ef12'
        #   'abc'      -> 'abc'
        $hextets = @()
        $remaining = $ProfileId
        while ($remaining.Length -gt 4) {
            # Gruplar SAGDAN olusur; bastaki grup kisa kalabilir.
            $hextets = @($remaining.Substring($remaining.Length - 4)) + $hextets
            $remaining = $remaining.Substring(0, $remaining.Length - 4)
        }
        if ($remaining.Length -gt 0) { $hextets = @($remaining) + $hextets }
        $profileHextets = ($hextets -join ':')

        $primary6 = "2a07:a8c0::$profileHextets"
        $secondary6 = "2a07:a8c1::$profileHextets"

        # NextDNS profil kimlikleri ONALTILIKTIR. ValidatePattern '_' ve '-' de
        # kabul ettigi icin gecersiz bir kimlik gecerli olmayan bir IPv6 uretebilir;
        # o durumda IPv6'yi HIC uygulamamak, yanlis profile yonlendirmekten iyidir.
        if ($ProfileId -cnotmatch '^[0-9a-fA-F]{1,20}$') {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "ProfileId '$ProfileId' gecerli onaltilik (<=20 karakter) degil; NextDNS IPv6 adresleri uretilemedi, yalnizca IPv4 + DoH uygulanacak."
            $primary6 = $null
            $secondary6 = $null
        }
    } elseif ($Provider -eq "Cloudflare") {
        $primary4 = "1.1.1.1"
        $secondary4 = "1.0.0.1"
        $primary6 = "2606:4700:4700::1111"
        $secondary6 = "2606:4700:4700::1001"
        $dohTemplate = "https://cloudflare-dns.com/dns-query"
    } elseif ($Provider -eq "Quad9") {
        $primary4 = "9.9.9.9"
        $secondary4 = "149.112.112.112"
        $primary6 = "2620:fe::fe"
        $secondary6 = "2620:fe::9"
        $dohTemplate = "https://dns.quad9.net/dns-query"
    } elseif ($Provider -eq "AdGuard") {
        $primary4 = "94.140.14.14"
        $secondary4 = "94.140.15.15"
        $primary6 = "2a10:50c0::ad1:ff"
        $secondary6 = "2a10:50c0::ad2:ff"
        $dohTemplate = "https://dns.adguard-dns.com/dns-query"
    }

    # $null IPv6 girisleri (gecersiz profil kimligi) listeden DUSER; aksi halde
    # Set-DnsClientServerAddress bos dizge alip tum atamayi reddeder.
    $allDnsIps = @(@($primary4, $secondary4, $primary6, $secondary6) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "     DNS OVER HTTPS YAPILANDIRMASI ($Provider)" -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
    Write-Host "[DNS] DoH Sablonu   : $dohTemplate" -ForegroundColor Yellow
    Write-Host "[DNS] IPv4 Adresleri: $primary4, $secondary4" -ForegroundColor Yellow
    Write-Host "[DNS] IPv6 Adresleri: $primary6, $secondary6" -ForegroundColor Yellow
    Write-Host "[DNS] DoH Politikasi: $(if ($DoHPolicy -eq 3) { '3 (Siki)' } else { '2 (Otomatik, fallback olabilir)' })" -ForegroundColor Yellow
    Write-Host "[DNS] No-Leak kapsami: $(if ($StrictNoLeak) { 'Acik' } else { 'Kapali' })" -ForegroundColor Yellow

    if ($isDryRun) {
        $scopeText = if ($StrictNoLeak) { "DNS, DoH, tarayici ve no-leak ayarlari" } else { "DNS ve DoH ayarlari; no-leak/tunel ayarlari degistirilmeden" }
        Write-Host "[DryRun] $scopeText simule edildi." -ForegroundColor Yellow
        return $true
    }

    if (-not $PSCmdlet.ShouldProcess($Provider, "DoH ve DNS ayarlarini uygula")) {
        return $false
    }

    $dnsMutated = $false
    try {
        $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq "Up" -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
        if ($adapters.Count -eq 0) { throw "Etkin fiziksel ag bagdastiricisi bulunamadi." }

        if ($StrictNoLeak -or $SaveState) {
            $saved = Save-KaanDnsState -Adapters $adapters -DohServerAddresses $allDnsIps -ConfigureBrowsers $applyBrowserPolicies -IncludeStrictNoLeak ([bool]$StrictNoLeak)
            if ($saved -is [bool] -and -not $saved) {
                throw "Onceki DNS durumu guvenle kaydedilemedigi icin ayarlar uygulanmadi."
            }
        }

        $dnsMutated = $true
        if ($shouldPurgeStaleDns) {
            Write-Host " -> [DNS] Etkin fiziksel bagdastiricilar yeni adreslerden once DHCP DNS durumuna aliniyor..." -ForegroundColor DarkGray
            foreach ($adapter in $adapters) {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ResetServerAddresses -ErrorAction Stop
            }
        }

        $dohCmd = Get-Command "Add-DnsClientDohServerAddress" -ErrorAction SilentlyContinue
        if ($dohCmd) {
            foreach ($ip in $allDnsIps) {
                $existing = Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue
                $arguments = @{
                    ServerAddress = $ip
                    DohTemplate = $dohTemplate
                    AllowFallbackToUdp = $AllowFallbackToUdp
                    AutoUpgrade = $true
                    ErrorAction = "Stop"
                }
                if ($null -ne $existing) { Set-DnsClientDohServerAddress @arguments }
                else { Add-DnsClientDohServerAddress @arguments }
                Write-Host " -> [OK] Windows DoH sablonu: $ip -> $dohTemplate" -ForegroundColor Green
            }
        } else {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Bu Windows surumunde DoH sunucu adresi cmdlet'i bulunamadi; yalniz DNS adresleri ve desteklenen politikalar uygulanacak."
        }

        $ipv4Servers = @(@($primary4, $secondary4) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $ipv6Servers = @(@($primary6, $secondary6) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $dnscacheBase = "HKLM:\System\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"

        foreach ($adapter in $adapters) {
            $ipv6Enabled = $true
            if (Get-Command -Name 'Get-NetAdapterBinding' -ErrorAction SilentlyContinue) {
                try {
                    $binding = Get-NetAdapterBinding -Name $adapter.Name -ComponentID 'ms_tcpip6' -ErrorAction SilentlyContinue | Select-Object -First 1
                    if ($null -ne $binding -and $binding.Enabled -eq $false) {
                        $ipv6Enabled = $false
                    }
                } catch {
                    $ipv6Enabled = $true
                }
            }

            if ($ipv4Servers.Count -gt 0) {
                Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ServerAddresses $ipv4Servers -ErrorAction Stop
            }
            if ($ipv6Enabled -and $ipv6Servers.Count -gt 0) {
                try {
                    Set-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ServerAddresses $ipv6Servers -ErrorAction Stop
                } catch {
                    Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "IPv6 DNS atamasi $($adapter.Name) bagdastiricisinda atlandi: $($_.Exception.Message)"
                }
            }

            if ($dohCmd -and $adapter.InterfaceGuid) {
                $guidStr = ([guid]$adapter.InterfaceGuid).ToString("B").ToLowerInvariant()
                $ifaceParams = "$dnscacheBase\$guidStr"
                $ifaceDohIps = if ($ipv6Enabled) { $allDnsIps } else { $ipv4Servers }
                foreach ($ip in $ifaceDohIps) {
                    $leaf = if ($ip.Contains(':')) { 'Doh6' } else { 'Doh' }
                    $regPath = "$ifaceParams\DohInterfaceSettings\$leaf\$ip"
                    try {
                        if (-not (Test-Path -LiteralPath $regPath)) {
                            New-Item -Path $regPath -Force -ErrorAction Stop | Out-Null
                        }
                        New-ItemProperty -Path $regPath -Name "DohFlags" -Value 1 -PropertyType QWord -Force -ErrorAction Stop | Out-Null
                    } catch {
                        Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "DohInterfaceSettings yazilamadi ($($adapter.Name) / $ip): $($_.Exception.Message)"
                    }
                }
            }
            Write-Host " -> [OK] DNS atandi: $($adapter.Name)" -ForegroundColor Green
        }

        if ($dohCmd) {
            $registryResult = Set-KaanRegistry -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -Type "DWord" -Value $DoHPolicy
            if ($registryResult -is [bool] -and -not $registryResult) { throw "Windows DoH politikasi yazilamadi." }
        } else {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Windows 10 / eski surumde DoHPolicy kaydi yazilmadi; yalnizca duz DNS adresleri uygulandi."
        }

        if ($applyBrowserPolicies) {
            $browserDohMode = if ($StrictNoLeak -or ($DoHPolicy -eq 3 -and -not $AllowFallbackToUdp)) { "secure" } else { "automatic" }
            foreach ($entry in @(
                @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Values = @{ DnsOverHttpsMode = $browserDohMode; DnsOverHttpsTemplates = $dohTemplate } },
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Values = @{ DnsOverHttpsMode = $browserDohMode; DnsOverHttpsTemplates = $dohTemplate } },
                @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Values = @{ DnsOverHttpsMode = $browserDohMode; DnsOverHttpsTemplates = $dohTemplate } }
            )) {
                foreach ($name in $entry.Values.Keys) {
                    $result = Set-KaanRegistry -Path $entry.Path -Name $name -Type "String" -Value $entry.Values[$name]
                    if ($result -is [bool] -and -not $result) { throw "Tarayici DoH politikasi yazilamadi: $($entry.Path)\$name" }
                }
            }
            $ffLocked = if ($StrictNoLeak) { 1 } else { 0 }
            foreach ($firefoxValue in @(
                @{ Name = "Enabled"; Type = "DWord"; Value = 1 },
                @{ Name = "ProviderURL"; Type = "String"; Value = $dohTemplate },
                @{ Name = "Locked"; Type = "DWord"; Value = $ffLocked }
            )) {
                $result = Set-KaanRegistry -Path "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS" -Name $firefoxValue.Name -Type $firefoxValue.Type -Value $firefoxValue.Value
                if ($result -is [bool] -and -not $result) { throw "Firefox DoH politikasi yazilamadi: $($firefoxValue.Name)" }
            }
        }

        if ($StrictNoLeak) {
            foreach ($policy in @(
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"; Name = "DisableSmartNameResolution"; Value = 1 },
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"; Name = "EnableMulticast"; Value = 0 },
                @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad"; Name = "WpadOverride"; Value = 1 }
            )) {
                $result = Set-KaanRegistry -Path $policy.Path -Name $policy.Name -Type "DWord" -Value $policy.Value
                if ($result -is [bool] -and -not $result) { throw "No-leak politikasi yazilamadi: $($policy.Name)" }
            }

            foreach ($adapter in $adapters) {
                $guidText = [string]$adapter.InterfaceGuid
                if ([string]::IsNullOrWhiteSpace($guidText)) { continue }
                $guidText = ([guid]$guidText).ToString("B").ToUpperInvariant()
                $netBtPath = "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces\Tcpip_$guidText"
                $result = Set-KaanRegistry -Path $netBtPath -Name "NetbiosOptions" -Type "DWord" -Value 2
                if ($result -is [bool] -and -not $result) { throw "NetBIOS politikasi yazilamadi: $($adapter.Name)" }
            }

            if (Get-Command "Set-Net6to4Configuration" -ErrorAction SilentlyContinue) { Set-Net6to4Configuration -State Disabled -ErrorAction Stop }
            if (Get-Command "Set-NetIsatapConfiguration" -ErrorAction SilentlyContinue) { Set-NetIsatapConfiguration -State Disabled -ErrorAction Stop }
            if (Get-Command "Set-NetTeredoConfiguration" -ErrorAction SilentlyContinue) { Set-NetTeredoConfiguration -Type Disabled -ErrorAction Stop }
            Write-Host " -> [OK] Siki mod ek ayarlari uygulandi; onceki durum geri alma icin saklandi." -ForegroundColor Green
        }

        Clear-DnsClientCache -ErrorAction SilentlyContinue
        $completion = if ($StrictNoLeak) { "$Provider DoH + tarayici + siki no-leak" } else { "$Provider DoH (no-leak/tunel ayarlari degismedi)" }
        Write-Host " [DNS] Yapilandirma tamamlandi: $completion" -ForegroundColor Green
        Write-Host "====================================================================`n" -ForegroundColor Cyan
        return $true
    } catch {
        Write-Error "DNS yapilandirma hatasi: $($_.Exception.Message)"
        if ($dnsMutated -and ($StrictNoLeak -or $SaveState) -and (Get-Command -Name 'Restore-KaanDnsState' -ErrorAction SilentlyContinue)) {
            try {
                $null = Restore-KaanDnsState -DryRun:$false
                Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "DNS uygulamasi yarida kaldigi icin onceki durum geri yuklendi."
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "DNS geri alma da basarisiz oldu: $($_.Exception.Message)"
            }
        }
        return $false
    }
}
