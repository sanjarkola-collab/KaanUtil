function Get-KaanDnsStatePath {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([string]$StatePath)

    if (-not [string]::IsNullOrWhiteSpace($StatePath)) {
        return [IO.Path]::GetFullPath($StatePath)
    }

    $programDataRoot = [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonApplicationData)
    return (Join-Path $programDataRoot "KaanUtil\State\dns-strict-v1.json")
}

function Test-KaanDnsStateObject {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([Parameter(Mandatory)]$State)

    try {
        if ($State.StateVersion -ne 1 -or $State.Complete -ne $true) { return $false }
        if ($State.IncludeStrictNoLeak -isnot [bool] -or $State.ConfigureBrowsers -isnot [bool]) { return $false }
        if ($State.DohSupported -isnot [bool]) { return $false }

        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $currentSid = if ($identity -and $identity.User) { [string]$identity.User.Value } else { $null }
        if ([string]::IsNullOrWhiteSpace($currentSid) -or [string]$State.UserSid -ne $currentSid) { return $false }

        $knownDohAddresses = @(
            "45.90.28.0", "45.90.30.0",
            "1.1.1.1", "1.0.0.1", "2606:4700:4700::1111", "2606:4700:4700::1001",
            "9.9.9.9", "149.112.112.112", "2620:fe::fe", "2620:fe::9",
            "94.140.14.14", "94.140.15.15", "2a10:50c0::ad1:ff", "2a10:50c0::ad2:ff"
        )
        $adapterIndexes = @{}
        $adapterGuids = @{}
        $adapters = @($State.Adapters)
        if ($adapters.Count -lt 1 -or $adapters.Count -gt 64) { return $false }
        foreach ($adapter in $adapters) {
            $index = 0
            if (-not [int]::TryParse([string]$adapter.InterfaceIndex, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$index) -or $index -le 0 -or $adapterIndexes.ContainsKey($index)) { return $false }
            $adapterIndexes[$index] = $true
            $parsedGuid = [guid]::Empty
            if (-not [guid]::TryParse([string]$adapter.InterfaceGuid, [ref]$parsedGuid) -or $parsedGuid -eq [guid]::Empty) { return $false }
            $normalizedGuid = $parsedGuid.ToString("B").ToUpperInvariant()
            if ($adapterGuids.ContainsKey($normalizedGuid)) { return $false }
            $adapterGuids[$normalizedGuid] = $true
            if (([string]$adapter.Name).Length -gt 256) { return $false }
            $families = @($adapter.AddressFamilies)
            if ($families.Count -lt 1 -or $families.Count -gt 2) { return $false }
            $seenFamilies = @{}
            foreach ($family in $families) {
                $familyCode = [int]$family.AddressFamily
                if (@(2, 23) -notcontains $familyCode -or $seenFamilies.ContainsKey($familyCode) -or $family.WasAutomatic -isnot [bool]) { return $false }
                $seenFamilies[$familyCode] = $true
                if (@($family.ServerAddresses).Count -gt 16) { return $false }
                foreach ($server in @($family.ServerAddresses)) {
                    $parsedIp = $null
                    if (-not [Net.IPAddress]::TryParse([string]$server, [ref]$parsedIp)) { return $false }
                    if (($familyCode -eq 2 -and $parsedIp.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetwork) -or
                        ($familyCode -eq 23 -and $parsedIp.AddressFamily -ne [Net.Sockets.AddressFamily]::InterNetworkV6)) { return $false }
                }
            }
        }

        $seenDohAddresses = @{}
        $dohRecords = @($State.DohRecords)
        if ($dohRecords.Count -lt 1 -or $dohRecords.Count -gt 24) { return $false }
        foreach ($record in $dohRecords) {
            $serverAddress = [string]$record.ServerAddress
            $parsedIp = $null
            $isKnownDoh = ($knownDohAddresses -contains $serverAddress) -or ($serverAddress -imatch '^2a07:a8c[01]:([0-9a-f]{0,4}:){0,5}[0-9a-f]{0,4}$')
            if (-not [Net.IPAddress]::TryParse($serverAddress, [ref]$parsedIp) -or -not $isKnownDoh -or $seenDohAddresses.ContainsKey($serverAddress)) { return $false }
            $seenDohAddresses[$serverAddress] = $true
            if ($record.Exists -isnot [bool] -or $record.AllowFallbackToUdp -isnot [bool] -or $record.AutoUpgrade -isnot [bool]) { return $false }
            if ($State.DohSupported -eq $false -and $record.Exists -eq $true) { return $false }
            if ($record.Exists -eq $true) {
                $templateUri = $null
                if (-not [Uri]::TryCreate([string]$record.DohTemplate, [UriKind]::Absolute, [ref]$templateUri) -or $templateUri.Scheme -ne "https" -or ([string]$record.DohTemplate).Length -gt 2048) { return $false }
            }
        }

        $allowedRegistry = @{}
        function Add-KaanAllowedDnsRegistryValue([string]$Path, [string]$Name) { $allowedRegistry[($Path.ToLowerInvariant() + "`n" + $Name.ToLowerInvariant())] = $true }
        $dnsPolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"
        Add-KaanAllowedDnsRegistryValue $dnsPolicyPath "DoHPolicy"
        if ($State.ConfigureBrowsers -eq $true) {
            foreach ($entry in @(
                @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                @{ Path = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"; Names = @("Enabled", "ProviderURL", "Locked") }
            )) {
                foreach ($name in $entry.Names) { Add-KaanAllowedDnsRegistryValue $entry.Path $name }
            }
        }
        if ($State.IncludeStrictNoLeak -eq $true) {
            Add-KaanAllowedDnsRegistryValue $dnsPolicyPath "DisableSmartNameResolution"
            Add-KaanAllowedDnsRegistryValue $dnsPolicyPath "EnableMulticast"
            Add-KaanAllowedDnsRegistryValue "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad" "WpadOverride"
            foreach ($guidText in $adapterGuids.Keys) {
                Add-KaanAllowedDnsRegistryValue "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces\Tcpip_$guidText" "NetbiosOptions"
            }
        }

        $seenRegistry = @{}
        $registryValues = @($State.RegistryValues)
        if ($registryValues.Count -ne $allowedRegistry.Count) { return $false }
        foreach ($registryState in $registryValues) {
            $key = ([string]$registryState.Path).ToLowerInvariant() + "`n" + ([string]$registryState.Name).ToLowerInvariant()
            if (-not $allowedRegistry.ContainsKey($key) -or $seenRegistry.ContainsKey($key)) { return $false }
            $seenRegistry[$key] = $true
            if ($registryState.Exists -isnot [bool]) { return $false }
            if ($registryState.Exists -eq $true) {
                if (@("String", "ExpandString", "Binary", "DWord", "MultiString", "QWord") -notcontains [string]$registryState.Type) { return $false }
                if (($registryState.Value | ConvertTo-Json -Compress -Depth 4).Length -gt 8192) { return $false }
            }
        }

        $sixToFourAllowed = @("Default", "Automatic", "Enabled", "Disabled")
        $isatapAllowed = @("Default", "Automatic", "Enabled", "Disabled")
        $teredoAllowed = @("Default", "Relay", "Client", "Server", "Disabled", "Automatic", "Enterpriseclient", "Natawareclient")
        foreach ($pair in @(
            @{ Value = [string]$State.Tunnels.SixToFour; Allowed = $sixToFourAllowed },
            @{ Value = [string]$State.Tunnels.Isatap; Allowed = $isatapAllowed },
            @{ Value = [string]$State.Tunnels.Teredo; Allowed = $teredoAllowed }
        )) {
            if (-not [string]::IsNullOrWhiteSpace($pair.Value) -and $pair.Allowed -notcontains $pair.Value) { return $false }
            if ($State.IncludeStrictNoLeak -eq $false -and -not [string]::IsNullOrWhiteSpace($pair.Value)) { return $false }
        }
        return $true
    } catch {
        return $false
    }
}

function Test-KaanDnsStateCoverage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][object[]]$Adapters,
        [Parameter(Mandatory)][string[]]$DohServerAddresses,
        [bool]$ConfigureBrowsers,
        [bool]$IncludeStrictNoLeak
    )

    if (-not (Test-KaanDnsStateObject -State $State)) { return $false }
    if ([bool]$State.ConfigureBrowsers -ne $ConfigureBrowsers -or [bool]$State.IncludeStrictNoLeak -ne $IncludeStrictNoLeak) { return $false }

    $savedAdapters = @($State.Adapters | ForEach-Object { "{0}|{1}" -f ([int]$_.InterfaceIndex), (([guid]$_.InterfaceGuid).ToString("B").ToUpperInvariant()) } | Sort-Object -Unique)
    $requestedAdapters = @($Adapters | ForEach-Object { "{0}|{1}" -f ([int]$_.InterfaceIndex), (([guid]$_.InterfaceGuid).ToString("B").ToUpperInvariant()) } | Sort-Object -Unique)
    if ($savedAdapters.Count -ne $requestedAdapters.Count -or (Compare-Object -ReferenceObject $savedAdapters -DifferenceObject $requestedAdapters)) { return $false }

    $savedDoh = @($State.DohRecords | ForEach-Object { [string]$_.ServerAddress } | Sort-Object -Unique)
    $requestedDoh = @($DohServerAddresses | ForEach-Object { [string]$_ } | Sort-Object -Unique)
    if ($savedDoh.Count -ne $requestedDoh.Count -or (Compare-Object -ReferenceObject $savedDoh -DifferenceObject $requestedDoh)) { return $false }
    return $true
}

function Get-KaanDnsRegistryValueState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    $exists = $false
    $value = $null
    $kind = "String"
    if (Test-Path -LiteralPath $Path) {
        try {
            $item = Get-Item -LiteralPath $Path -ErrorAction Stop
            $property = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
            $value = $property.$Name
            $kind = [string]$item.GetValueKind($Name)
            $exists = $true
        } catch [Management.Automation.PSArgumentException] {
            $exists = $false
        } catch [Management.Automation.ItemNotFoundException] {
            $exists = $false
        }
    }

    return [pscustomobject]@{
        Path = $Path
        Name = $Name
        Exists = $exists
        Type = $kind
        Value = $value
    }
}

function Save-KaanDnsState {
    <# Saves the strict DNS tweak's pre-change state once. #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][object[]]$Adapters,
        [Parameter(Mandatory)][string[]]$DohServerAddresses,
        [bool]$ConfigureBrowsers = $true,
        [bool]$IncludeStrictNoLeak = $true,
        [string]$StatePath,
        [switch]$DryRun
    )

    if ($DryRun) { return $true }

    $resolvedStatePath = Get-KaanDnsStatePath -StatePath $StatePath
    if (Test-Path -LiteralPath $resolvedStatePath -PathType Leaf) {
        # The undo replays this record with admin rights; a file a standard user planted before the
        # first run was kept as "the original" and restored later
        if (-not (Test-KaanTrustedStateFile -Path $resolvedStatePath)) {
            Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Mevcut DNS geri alma kaydinin sahibi guvenilir degil; kullanilmadi ve DNS degistirilmedi: $resolvedStatePath"
            return $false
        }
        try {
            $existingState = Get-Content -LiteralPath $resolvedStatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if (Test-KaanDnsStateCoverage -State $existingState -Adapters $Adapters -DohServerAddresses $DohServerAddresses -ConfigureBrowsers $ConfigureBrowsers -IncludeStrictNoLeak $IncludeStrictNoLeak) {
                return $true
            }
            if (-not (Test-KaanDnsStateObject -State $existingState)) {
                Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Mevcut DNS geri alma kaydi gecersiz; guvenlik icin uzerine yazilmadi: $resolvedStatePath"
                return $false
            }

            # Merge newly requested DoH server addresses, browser policies, or strict no-leak keys into the original pre-change record
            $dohList = [System.Collections.Generic.List[object]]::new()
            $seenDoh = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($rec in @($existingState.DohRecords)) {
                $dohList.Add($rec)
                [void]$seenDoh.Add([string]$rec.ServerAddress)
            }
            $dohSupportedNow = [bool]$existingState.DohSupported
            $hasGetDoh = $null -ne (Get-Command "Get-DnsClientDohServerAddress" -ErrorAction SilentlyContinue)
            foreach ($srv in @($DohServerAddresses | Select-Object -Unique)) {
                if ($seenDoh.Add([string]$srv)) {
                    $recNow = if ($dohSupportedNow -and $hasGetDoh) { @(Get-DnsClientDohServerAddress -ServerAddress $srv -ErrorAction SilentlyContinue) | Select-Object -First 1 } else { $null }
                    $dohList.Add([pscustomobject]@{
                        ServerAddress = [string]$srv
                        Exists = ($null -ne $recNow)
                        DohTemplate = if ($recNow) { [string]$recNow.DohTemplate } else { $null }
                        AllowFallbackToUdp = if ($recNow) { [bool]$recNow.AllowFallbackToUdp } else { $false }
                        AutoUpgrade = if ($recNow) { [bool]$recNow.AutoUpgrade } else { $false }
                    })
                }
            }

            $mergedConfigureBrowsers = ([bool]$existingState.ConfigureBrowsers) -or $ConfigureBrowsers
            $mergedStrictNoLeak = ([bool]$existingState.IncludeStrictNoLeak) -or $IncludeStrictNoLeak
            $regList = [System.Collections.Generic.List[object]]::new()
            $seenReg = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($rv in @($existingState.RegistryValues)) {
                $regList.Add($rv)
                [void]$seenReg.Add(([string]$rv.Path).ToLowerInvariant() + "`n" + ([string]$rv.Name).ToLowerInvariant())
            }
            $dnsPolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"
            if ($mergedConfigureBrowsers -and -not ([bool]$existingState.ConfigureBrowsers)) {
                foreach ($entry in @(
                    @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                    @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                    @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                    @{ Path = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"; Names = @("Enabled", "ProviderURL", "Locked") }
                )) {
                    foreach ($name in $entry.Names) {
                        $rk = ($entry.Path).ToLowerInvariant() + "`n" + $name.ToLowerInvariant()
                        if ($seenReg.Add($rk)) { $regList.Add((Get-KaanDnsRegistryValueState -Path $entry.Path -Name $name)) }
                    }
                }
            }
            $mergedTunnels = $existingState.Tunnels
            if ($mergedStrictNoLeak -and -not ([bool]$existingState.IncludeStrictNoLeak)) {
                foreach ($p in @(
                    @{ Path = $dnsPolicyPath; Name = "DisableSmartNameResolution" },
                    @{ Path = $dnsPolicyPath; Name = "EnableMulticast" },
                    @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad"; Name = "WpadOverride" }
                )) {
                    $rk = ($p.Path).ToLowerInvariant() + "`n" + ($p.Name).ToLowerInvariant()
                    if ($seenReg.Add($rk)) { $regList.Add((Get-KaanDnsRegistryValueState -Path $p.Path -Name $p.Name)) }
                }
                foreach ($ad in @($existingState.Adapters)) {
                    $gText = [string]$ad.InterfaceGuid
                    if (-not [string]::IsNullOrWhiteSpace($gText)) {
                        $nbPath = "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces\Tcpip_$gText"
                        $rk = $nbPath.ToLowerInvariant() + "`nnetbiosoptions"
                        if ($seenReg.Add($rk)) { $regList.Add((Get-KaanDnsRegistryValueState -Path $nbPath -Name "NetbiosOptions")) }
                    }
                }
                $mergedTunnels = [ordered]@{ SixToFour = $null; Isatap = $null; Teredo = $null }
                if (Get-Command "Get-Net6to4Configuration" -ErrorAction SilentlyContinue) { $mergedTunnels.SixToFour = [string](Get-Net6to4Configuration -ErrorAction Stop).State }
                if (Get-Command "Get-NetIsatapConfiguration" -ErrorAction SilentlyContinue) { $mergedTunnels.Isatap = [string](Get-NetIsatapConfiguration -ErrorAction Stop).State }
                if (Get-Command "Get-NetTeredoConfiguration" -ErrorAction SilentlyContinue) { $mergedTunnels.Teredo = [string](Get-NetTeredoConfiguration -ErrorAction Stop).Type }
            }

            $mergedAdapters = [System.Collections.Generic.List[object]]::new()
            $seenGuids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($ea in @($existingState.Adapters)) {
                if ($null -ne $ea) {
                    $mergedAdapters.Add($ea)
                    if (-not [string]::IsNullOrWhiteSpace([string]$ea.InterfaceGuid)) {
                        $eaGuid = ([guid]$ea.InterfaceGuid).ToString("B").ToUpperInvariant()
                        [void]$seenGuids.Add($eaGuid)
                    }
                }
            }
            if ($null -ne $Adapters) {
                foreach ($newAd in @($Adapters)) {
                    if ($null -eq $newAd -or [string]::IsNullOrWhiteSpace([string]$newAd.InterfaceGuid)) { continue }
                    $normGuid = ([guid]$newAd.InterfaceGuid).ToString("B").ToUpperInvariant()
                    if ($seenGuids.Add($normGuid)) {
                        $ipv4Path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$normGuid"
                        $ipv6Path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\$normGuid"
                        $ipv4Ns = Get-KaanDnsRegistryValueState -Path $ipv4Path -Name "NameServer"
                        $ipv6Ns = Get-KaanDnsRegistryValueState -Path $ipv6Path -Name "NameServer"
                        $adFamilies = @()
                        foreach ($fc in @(2, 23)) {
                            $dnsObj = Get-DnsClientServerAddress -InterfaceIndex $newAd.InterfaceIndex -AddressFamily $fc -ErrorAction Stop
                            $svrs = if ($null -ne $dnsObj) { @($dnsObj.ServerAddresses | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { [string]$_ } | Select-Object -Unique) } else { @() }
                            $nsState = if ($fc -eq 2) { $ipv4Ns } else { $ipv6Ns }
                            $isManual = ($null -ne $nsState -and $nsState.Exists -and -not [string]::IsNullOrWhiteSpace([string]$nsState.Value))
                            $adFamilies += [pscustomobject]@{
                                AddressFamily   = $fc
                                WasAutomatic    = -not $isManual
                                ServerAddresses = $svrs
                            }
                        }
                        $mergedAdapters.Add([pscustomobject]@{
                            InterfaceIndex  = [int]$newAd.InterfaceIndex
                            InterfaceGuid   = $normGuid
                            Name            = [string]$newAd.Name
                            AddressFamilies = @($adFamilies)
                        })
                        if ($mergedStrictNoLeak) {
                            $nbPath = "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces\Tcpip_$normGuid"
                            $rk = $nbPath.ToLowerInvariant() + "`nnetbiosoptions"
                            if ($seenReg.Add($rk)) { $regList.Add((Get-KaanDnsRegistryValueState -Path $nbPath -Name "NetbiosOptions")) }
                        }
                    }
                }
            }

            if ($dohList.Count -gt 24) {
                Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Mevcut DNS geri alma kaydi maksimum DoH kaydi sinirinda (24); yeni kayit eklenemedi."
                return $false
            }

            $mergedState = [ordered]@{
                StateVersion = 1
                Complete = $true
                SavedAtUtc = [string]$existingState.SavedAtUtc
                UserSid = [string]$existingState.UserSid
                IncludeStrictNoLeak = $mergedStrictNoLeak
                ConfigureBrowsers = $mergedConfigureBrowsers
                Adapters = @($mergedAdapters.ToArray())
                DohSupported = $dohSupportedNow
                DohRecords = @($dohList | ForEach-Object { $_ })
                RegistryValues = @($regList | ForEach-Object { $_ })
                Tunnels = $mergedTunnels
            }
            $mergedObj = [pscustomobject]$mergedState
            if (-not (Test-KaanDnsStateObject -State $mergedObj)) {
                return $false
            }
            $dir = Split-Path -Parent $resolvedStatePath
            if (-not (Set-KaanSecureDirectory -Path $dir -Component "DNS")) { return $false }
            $tmpMerge = Join-Path $dir (".{0}.{1}.tmp" -f ([IO.Path]::GetFileName($resolvedStatePath)), [guid]::NewGuid().ToString("N"))
            try {
                [IO.File]::WriteAllText($tmpMerge, ($mergedState | ConvertTo-Json -Depth 10), (New-Object Text.UTF8Encoding($false)))
                [IO.File]::Replace($tmpMerge, $resolvedStatePath, [NullString]::Value)
            } finally {
                if (Test-Path -LiteralPath $tmpMerge -PathType Leaf) { Remove-Item -LiteralPath $tmpMerge -Force -ErrorAction SilentlyContinue }
            }
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Mevcut DNS geri alma kaydi gecersiz; guvenlik icin uzerine yazilmadi: $resolvedStatePath"
            return $false
        }
    }

    try {
        $adapterStates = New-Object System.Collections.Generic.List[object]
        foreach ($adapter in @($Adapters)) {
            $dnsRows = @(Get-DnsClientServerAddress -InterfaceIndex $adapter.InterfaceIndex -ErrorAction Stop)
            $guidText = [string]$adapter.InterfaceGuid
            if (-not [string]::IsNullOrWhiteSpace($guidText)) {
                $guidText = ([guid]$guidText).ToString("B").ToUpperInvariant()
            }
            $ipv4Path = if ($guidText) { "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guidText" } else { $null }
            $ipv6Path = if ($guidText) { "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\$guidText" } else { $null }
            $ipv4NameServer = if ($ipv4Path) { Get-KaanDnsRegistryValueState -Path $ipv4Path -Name "NameServer" } else { $null }
            $ipv6NameServer = if ($ipv6Path) { Get-KaanDnsRegistryValueState -Path $ipv6Path -Name "NameServer" } else { $null }
            $addressFamilies = foreach ($dnsRow in $dnsRows) {
                $familyCode = [int]$dnsRow.AddressFamily
                if (@(2, 23) -notcontains $familyCode) { continue }
                $nameServerState = if ($familyCode -eq 2) { $ipv4NameServer } else { $ipv6NameServer }
                $manual = ($null -ne $nameServerState -and $nameServerState.Exists -and -not [string]::IsNullOrWhiteSpace([string]$nameServerState.Value))
                [pscustomobject]@{
                    AddressFamily = $familyCode
                    WasAutomatic = -not $manual
                    ServerAddresses = @($dnsRow.ServerAddresses | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -Unique)
                }
            }
            $adapterStates.Add([pscustomobject]@{
                InterfaceIndex = [int]$adapter.InterfaceIndex
                InterfaceGuid = $guidText
                Name = [string]$adapter.Name
                AddressFamilies = @($addressFamilies)
            })
        }

        $dohSupported = $null -ne (Get-Command "Get-DnsClientDohServerAddress" -ErrorAction SilentlyContinue)
        $dohStates = New-Object System.Collections.Generic.List[object]
        foreach ($serverAddress in @($DohServerAddresses | Select-Object -Unique)) {
            $record = $null
            if ($dohSupported) {
                $record = @(Get-DnsClientDohServerAddress -ServerAddress $serverAddress -ErrorAction SilentlyContinue) | Select-Object -First 1
            }
            $dohStates.Add([pscustomobject]@{
                ServerAddress = $serverAddress
                Exists = ($null -ne $record)
                DohTemplate = if ($record) { [string]$record.DohTemplate } else { $null }
                AllowFallbackToUdp = if ($record) { [bool]$record.AllowFallbackToUdp } else { $false }
                AutoUpgrade = if ($record) { [bool]$record.AutoUpgrade } else { $false }
            })
        }

        $registryStates = New-Object System.Collections.Generic.List[object]
        $dnsPolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"
        $registryStates.Add((Get-KaanDnsRegistryValueState -Path $dnsPolicyPath -Name "DoHPolicy"))
        if ($IncludeStrictNoLeak) {
            $registryStates.Add((Get-KaanDnsRegistryValueState -Path $dnsPolicyPath -Name "DisableSmartNameResolution"))
            $registryStates.Add((Get-KaanDnsRegistryValueState -Path $dnsPolicyPath -Name "EnableMulticast"))
            $registryStates.Add((Get-KaanDnsRegistryValueState -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad" -Name "WpadOverride"))
        }

        if ($ConfigureBrowsers) {
            foreach ($entry in @(
                @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Names = @("DnsOverHttpsMode", "DnsOverHttpsTemplates") },
                @{ Path = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"; Names = @("Enabled", "ProviderURL", "Locked") }
            )) {
                foreach ($name in $entry.Names) {
                    $registryStates.Add((Get-KaanDnsRegistryValueState -Path $entry.Path -Name $name))
                }
            }
        }

        if ($IncludeStrictNoLeak) {
            foreach ($adapter in $adapterStates) {
                if (-not [string]::IsNullOrWhiteSpace([string]$adapter.InterfaceGuid)) {
                    $netBtPath = "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces\Tcpip_$($adapter.InterfaceGuid)"
                    $registryStates.Add((Get-KaanDnsRegistryValueState -Path $netBtPath -Name "NetbiosOptions"))
                }
            }
        }

        $tunnelState = [ordered]@{ SixToFour = $null; Isatap = $null; Teredo = $null }
        if ($IncludeStrictNoLeak -and (Get-Command "Get-Net6to4Configuration" -ErrorAction SilentlyContinue)) {
            $row = Get-Net6to4Configuration -ErrorAction Stop
            $tunnelState.SixToFour = [string]$row.State
        }
        if ($IncludeStrictNoLeak -and (Get-Command "Get-NetIsatapConfiguration" -ErrorAction SilentlyContinue)) {
            $row = Get-NetIsatapConfiguration -ErrorAction Stop
            $tunnelState.Isatap = [string]$row.State
        }
        if ($IncludeStrictNoLeak -and (Get-Command "Get-NetTeredoConfiguration" -ErrorAction SilentlyContinue)) {
            $row = Get-NetTeredoConfiguration -ErrorAction Stop
            $tunnelState.Teredo = [string]$row.Type
        }

        # Snapshot DohInterfaceSettings per adapter so Undo removes orphaned DohFlags overrides
        $dohIfaceRecords = New-Object System.Collections.Generic.List[object]
        $dnscacheBase = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters'
        foreach ($adapter in $adapterStates) {
            if ([string]::IsNullOrWhiteSpace([string]$adapter.InterfaceGuid)) { continue }
            $gLow = ([guid]$adapter.InterfaceGuid).ToString('B').ToLowerInvariant()
            $diRoot = "$dnscacheBase\$gLow\DohInterfaceSettings"
            foreach ($leaf in @('Doh', 'Doh6')) {
                $leafPath = "$diRoot\$leaf"
                if (Test-Path -LiteralPath $leafPath -PathType Container) {
                    foreach ($ipKey in @(Get-ChildItem -LiteralPath $leafPath -ErrorAction SilentlyContinue)) {
                        $flagVal = $null
                        try {
                            $fp = Get-ItemProperty -LiteralPath $ipKey.PSPath -Name 'DohFlags' -ErrorAction SilentlyContinue
                            if ($null -ne $fp -and $null -ne $fp.PSObject.Properties['DohFlags']) { $flagVal = [int64]$fp.DohFlags }
                        } catch { $flagVal = $null }
                        $dohIfaceRecords.Add([pscustomobject]@{
                            InterfaceGuid = $gLow
                            Leaf          = $leaf
                            ServerIp      = [string]$ipKey.PSChildName
                            HadDohFlags   = ($null -ne $flagVal)
                            DohFlags      = $flagVal
                        })
                    }
                }
            }
        }

        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $state = [ordered]@{
            StateVersion = 1
            Complete = $true
            SavedAtUtc = [DateTime]::UtcNow.ToString("o")
            UserSid = if ($identity -and $identity.User) { [string]$identity.User.Value } else { $null }
            IncludeStrictNoLeak = [bool]$IncludeStrictNoLeak
            ConfigureBrowsers = [bool]$ConfigureBrowsers
            Adapters = @($adapterStates | ForEach-Object { $_ })
            DohSupported = $dohSupported
            DohRecords = @($dohStates | ForEach-Object { $_ })
            DohInterfaceSettings = @($dohIfaceRecords | ForEach-Object { $_ })
            RegistryValues = @($registryStates | ForEach-Object { $_ })
            Tunnels = $tunnelState
        }

        $validationObject = [pscustomobject]$state
        if (-not (Test-KaanDnsStateObject -State $validationObject)) { throw "Olusturulan DNS geri alma kaydi kapsam dogrulamasindan gecemedi." }

        $directory = Split-Path -Parent $resolvedStatePath
        # Hardened: ProgramData lets a standard user create files in a folder made with New-Item
        if (-not (Set-KaanSecureDirectory -Path $directory -Component "DNS")) { throw "DNS geri alma klasoru guvenli sekilde hazirlanamadi: $directory" }
        $tempPath = Join-Path $directory (".{0}.{1}.tmp" -f ([IO.Path]::GetFileName($resolvedStatePath)), [guid]::NewGuid().ToString("N"))
        try {
            [IO.File]::WriteAllText($tempPath, ($state | ConvertTo-Json -Depth 10), (New-Object Text.UTF8Encoding($false)))
            [IO.File]::Move($tempPath, $resolvedStatePath)
        } finally {
            if (Test-Path -LiteralPath $tempPath -PathType Leaf) { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue }
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "DNS" -Message "Siki DNS ayarlarinin onceki durumu geri alma icin kaydedildi."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "DNS geri alma kaydi olusturulamadi; ayarlar uygulanmadi: $($_.Exception.Message) [$($_.InvocationInfo.ScriptLineNumber)]"
        return $false
    }
}

function Restore-KaanDnsState {
    <# Restores exactly the state saved by Save-KaanDnsState. #>
    [CmdletBinding()]
    param(
        [string]$StatePath,
        [switch]$DryRun
    )

    $resolvedStatePath = Get-KaanDnsStatePath -StatePath $StatePath
    if (-not (Test-Path -LiteralPath $resolvedStatePath -PathType Leaf)) {
        Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Siki DNS icin geri alma kaydi bulunamadi; sistem degistirilmedi."
        return $false
    }
    if (-not (Test-KaanTrustedStateFile -Path $resolvedStatePath)) {
        Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "DNS geri alma kaydinin sahibi guvenilir degil; sistem degistirilmedi: $resolvedStatePath"
        return $false
    }

    try {
        $state = Get-Content -LiteralPath $resolvedStatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if (-not (Test-KaanDnsStateObject -State $state)) { throw "Geri alma kaydi eksik, farkli kullaniciya ait veya izin verilen kapsamin disinda." }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "DNS geri alma kaydi okunamadi; sistem degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "[DryRun] Kayitli DNS, DoH, tarayici ve no-leak ayarlari onceki durumuna dondurulecek."
        return $true
    }

    $success = $true
    $physicalByGuid = @{}
    $physicalByIndex = @{}
    $physicalByName = @{}
    try {
        foreach ($adapter in @(Get-NetAdapter -Physical -ErrorAction Stop)) {
            $aIndex = [int]$adapter.InterfaceIndex
            $aGuid = if ($adapter.InterfaceGuid) { (([guid]$adapter.InterfaceGuid).ToString("B").ToUpperInvariant()) } else { $null }
            $physicalByIndex[$aIndex] = $adapter
            if ($aGuid) { $physicalByGuid[$aGuid] = $adapter }
            if (-not [string]::IsNullOrWhiteSpace([string]$adapter.Name)) { $physicalByName[[string]$adapter.Name] = $adapter }
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Fiziksel bagdastiricilar okunamadi: $($_.Exception.Message)"
        return $false
    }

    foreach ($adapterState in @($state.Adapters)) {
        $interfaceIndex = [int]$adapterState.InterfaceIndex
        $savedGuid = (([guid]$adapterState.InterfaceGuid).ToString("B").ToUpperInvariant())
        $savedName = [string]$adapterState.Name

        $matchedAdapter = $null
        if ($physicalByGuid.ContainsKey($savedGuid)) {
            $matchedAdapter = $physicalByGuid[$savedGuid]
        } elseif ($physicalByIndex.ContainsKey($interfaceIndex)) {
            $matchedAdapter = $physicalByIndex[$interfaceIndex]
        } elseif (-not [string]::IsNullOrWhiteSpace($savedName) -and $physicalByName.ContainsKey($savedName)) {
            $matchedAdapter = $physicalByName[$savedName]
        }

        $targetIndex = if ($matchedAdapter) { [int]$matchedAdapter.InterfaceIndex } else { $interfaceIndex }
        $familyStates = @($adapterState.AddressFamilies)
        $hasAutomaticFamily = @($familyStates | Where-Object { $_.WasAutomatic -eq $true }).Count -gt 0
        $manualServers = @($familyStates | Where-Object { $_.WasAutomatic -eq $false } | ForEach-Object { @($_.ServerAddresses) } | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -Unique)
        $manualFamilyCount = @($familyStates | Where-Object { $_.WasAutomatic -eq $false }).Count

        if ($manualFamilyCount -gt 0 -and $manualServers.Count -eq 0) {
            Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Bagdastirici DNS durumu geri yuklenemedi ($savedName): Kayitli statik DNS adresi bos."
            $success = $false
            continue
        }

        $cmdletRestored = $false
        if ($null -ne $matchedAdapter) {
            try {
                if ($hasAutomaticFamily) {
                    Set-DnsClientServerAddress -InterfaceIndex $targetIndex -ResetServerAddresses -ErrorAction Stop
                }
                if ($manualServers.Count -gt 0) {
                    Set-DnsClientServerAddress -InterfaceIndex $targetIndex -ServerAddresses $manualServers -ErrorAction Stop
                }
                $cmdletRestored = $true
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "DNS" -Message "Set-DnsClientServerAddress basarisiz ($savedName), kayit defteri geri yuklemesi deneniyor: $($_.Exception.Message)"
            }
        }

        if (-not $cmdletRestored) {
            # Disconnected physical adapter fallback via Tcpip/Tcpip6 interface registry
            $regRestored = $false
            try {
                foreach ($familyState in $familyStates) {
                    $familyCode = [int]$familyState.AddressFamily
                    $tcpSub = if ($familyCode -eq 2) { "Tcpip" } else { "Tcpip6" }
                    $ifaceRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$tcpSub\Parameters\Interfaces\$savedGuid"
                    if (Test-Path -LiteralPath $ifaceRegPath) {
                        $nsValue = if ($familyState.WasAutomatic -eq $true) { "" } else { (@($familyState.ServerAddresses) -join ",") }
                        Set-ItemProperty -LiteralPath $ifaceRegPath -Name "NameServer" -Value $nsValue -Type String -Force -ErrorAction Stop
                        $regRestored = $true
                    }
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "Bagdastirici DNS kayit defteri geri yuklenemedi ($savedName): $($_.Exception.Message)"
                $regRestored = $false
            }
            if (-not $regRestored) {
                Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Kayitli fiziksel bagdastirici geri yuklenemedi: $savedName"
                $success = $false
            }
        }
    }

    if ($state.DohSupported -eq $true) {
        $hasGet = $null -ne (Get-Command "Get-DnsClientDohServerAddress" -ErrorAction SilentlyContinue)
        $hasAdd = $null -ne (Get-Command "Add-DnsClientDohServerAddress" -ErrorAction SilentlyContinue)
        $hasSet = $null -ne (Get-Command "Set-DnsClientDohServerAddress" -ErrorAction SilentlyContinue)
        $hasRemove = $null -ne (Get-Command "Remove-DnsClientDohServerAddress" -ErrorAction SilentlyContinue)
        foreach ($record in @($state.DohRecords)) {
            try {
                $current = if ($hasGet) { @(Get-DnsClientDohServerAddress -ServerAddress $record.ServerAddress -ErrorAction SilentlyContinue) | Select-Object -First 1 } else { $null }
                if ($record.Exists -eq $true) {
                    if (-not $hasAdd -or -not $hasSet) { throw "Windows DoH geri yukleme komutlari kullanilabilir degil." }
                    $arguments = @{
                        ServerAddress = [string]$record.ServerAddress
                        DohTemplate = [string]$record.DohTemplate
                        AllowFallbackToUdp = [bool]$record.AllowFallbackToUdp
                        AutoUpgrade = [bool]$record.AutoUpgrade
                        ErrorAction = "Stop"
                    }
                    if ($current) { Set-DnsClientDohServerAddress @arguments }
                    else { Add-DnsClientDohServerAddress @arguments }
                } elseif ($current) {
                    if (-not $hasRemove) { throw "Windows DoH silme komutu kullanilabilir degil." }
                    Remove-DnsClientDohServerAddress -ServerAddress $record.ServerAddress -ErrorAction Stop
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "DoH kaydi geri yuklenemedi ($($record.ServerAddress)): $($_.Exception.Message)"
                $success = $false
            }
        }
        # Clean up DohInterfaceSettings overrides created for saved DoH server IPs
        $savedDiMap = @{}
        if ($null -ne $state.PSObject.Properties['DohInterfaceSettings'] -and $state.DohInterfaceSettings) {
            foreach ($di in @($state.DohInterfaceSettings)) {
                if ($null -ne $di -and $di.InterfaceGuid -and $di.Leaf -and $di.ServerIp) {
                    $diKey = "$(([string]$di.InterfaceGuid).ToLowerInvariant())|$($di.Leaf)|$($di.ServerIp)"
                    $savedDiMap[$diKey] = $di
                }
            }
        }
        $dnscacheBase = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters'
        foreach ($adapterState in @($state.Adapters)) {
            $gLow = (([guid]$adapterState.InterfaceGuid).ToString('B').ToLowerInvariant())
            foreach ($record in @($state.DohRecords)) {
                $ip = [string]$record.ServerAddress
                $leaf = if ($ip.Contains(':')) { 'Doh6' } else { 'Doh' }
                $regPath = "$dnscacheBase\$gLow\DohInterfaceSettings\$leaf\$ip"
                $diKey = "$gLow|$leaf|$ip"
                try {
                    if ($savedDiMap.ContainsKey($diKey) -and $savedDiMap[$diKey].HadDohFlags) {
                        if (-not (Test-Path -LiteralPath $regPath)) { New-Item -Path $regPath -Force -ErrorAction Stop | Out-Null }
                        New-ItemProperty -Path $regPath -Name 'DohFlags' -Value ([int64]$savedDiMap[$diKey].DohFlags) -PropertyType QWord -Force -ErrorAction Stop | Out-Null
                    } elseif (Test-Path -LiteralPath $regPath) {
                        Remove-Item -LiteralPath $regPath -Recurse -Force -ErrorAction Stop
                    }
                } catch {
                    Write-KaanUiLog -Level 'WARN' -Component 'DNS' -Message "DohInterfaceSettings geri yuklenemedi ($gLow / $ip): $($_.Exception.Message)"
                }
            }
        }
    }

    foreach ($registryState in @($state.RegistryValues)) {
        try {
            if ($registryState.Exists -eq $true) {
                $result = Set-KaanRegistry -Path $registryState.Path -Name $registryState.Name -Type $registryState.Type -Value $registryState.Value
                if ($result -is [bool] -and -not $result) { throw "Registry yardimcisi basarisiz sonuc dondurdu." }
            } else {
                if (Test-Path -LiteralPath $registryState.Path) {
                    $hasValue = $false
                    try {
                        Get-ItemProperty -LiteralPath $registryState.Path -Name $registryState.Name -ErrorAction Stop | Out-Null
                        $hasValue = $true
                    } catch [System.Management.Automation.PSArgumentException] {
                        $hasValue = $false
                    } catch [System.Management.Automation.ItemNotFoundException] {
                        $hasValue = $false
                    }
                    if ($hasValue) {
                        Remove-ItemProperty -LiteralPath $registryState.Path -Name $registryState.Name -Force -ErrorAction Stop
                    }
                }
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "DNS ilke kaydi geri yuklenemedi ($($registryState.Path)\$($registryState.Name)): $($_.Exception.Message)"
            $success = $false
        }
    }

    foreach ($tunnel in @(
        @{ Name = "6to4"; Value = $state.Tunnels.SixToFour; Command = "Set-Net6to4Configuration"; Parameter = "State" },
        @{ Name = "ISATAP"; Value = $state.Tunnels.Isatap; Command = "Set-NetIsatapConfiguration"; Parameter = "State" },
        @{ Name = "Teredo"; Value = $state.Tunnels.Teredo; Command = "Set-NetTeredoConfiguration"; Parameter = "Type" }
    )) {
        if ([string]::IsNullOrWhiteSpace([string]$tunnel.Value)) { continue }
        try {
            if (-not (Get-Command $tunnel.Command -ErrorAction SilentlyContinue)) { throw "$($tunnel.Command) kullanilabilir degil." }
            $arguments = @{ ErrorAction = "Stop" }
            $arguments[$tunnel.Parameter] = [string]$tunnel.Value
            & $tunnel.Command @arguments
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "DNS" -Message "$($tunnel.Name) durumu geri yuklenemedi: $($_.Exception.Message)"
            $success = $false
        }
    }

    if ($success) {
        Clear-DnsClientCache -ErrorAction SilentlyContinue
        # The settings are already back; a record locked by AV or an indexer used to turn that into
        # a throw. Left in place it only replays the same originals on a later undo.
        try {
            Remove-Item -LiteralPath $resolvedStatePath -Force -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "DNS geri yuklendi ancak geri alma kaydi silinemedi ($resolvedStatePath): $($_.Exception.Message)"
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "DNS" -Message "DNS, DoH, tarayici ve no-leak ayarlari kayitli onceki durumuna donduruldu."
        return $true
    }

    Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "DNS geri alma tam tamamlanamadi; yeniden denemek icin durum kaydi korundu."
    return $false
}
function Set-KaanDnsState {
    <#
    .SYNOPSIS
        Primary entrypoint and manager for Kaan DNS configuration state persistence and restoration.
    .DESCRIPTION
        Saves or restores the pre-change DNS configuration state across physical network adapters,
        DoH server addresses, browser DoH policies, and leak protection policies.
        Delegates to Save-KaanDnsState and Restore-KaanDnsState.
    .PARAMETER Action
        Operation to execute: 'Save', 'Restore', or 'Path'. Default is 'Save' when Adapters are supplied,
        or 'Restore' when -Restore/-Undo is specified.
    .PARAMETER Adapters
        Network adapter objects whose DNS configurations should be captured.
    .PARAMETER DohServerAddresses
        List of DNS over HTTPS server IP addresses.
    .PARAMETER ConfigureBrowsers
        Whether browser DoH policy registry keys are included in state management. Default is $true.
    .PARAMETER IncludeStrictNoLeak
        Whether strict anti-leak registry and interface configurations are included. Default is $true.
    .PARAMETER StatePath
        Optional custom path to the state JSON file.
    .PARAMETER Restore
        Switch indicating state restoration rather than capture.
    .PARAMETER Undo
        Alias for -Restore.
    .PARAMETER DryRun
        Simulates state saving or restoration without modifying system state or disk files.
    .OUTPUTS
        [bool] $true if the operation succeeded, $false otherwise.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Save')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(ParameterSetName = 'Save')]
        [Parameter(ParameterSetName = 'Restore')]
        [ValidateSet('Save', 'Restore', 'Path')]
        [string]$Action,

        [Parameter(ParameterSetName = 'Save')]
        [object[]]$Adapters,

        [Parameter(ParameterSetName = 'Save')]
        [string[]]$DohServerAddresses,

        [Parameter(ParameterSetName = 'Save')]
        [bool]$ConfigureBrowsers = $true,

        [Parameter(ParameterSetName = 'Save')]
        [bool]$IncludeStrictNoLeak = $true,

        [Parameter(ParameterSetName = 'Save')]
        [Parameter(ParameterSetName = 'Restore')]
        [string]$StatePath,

        [Parameter(ParameterSetName = 'Restore')]
        [switch]$Restore,

        [Parameter(ParameterSetName = 'Restore')]
        [switch]$Undo,

        [Parameter(ParameterSetName = 'Save')]
        [Parameter(ParameterSetName = 'Restore')]
        [switch]$DryRun
    )

    if ($Action -eq 'Path') {
        return (Get-KaanDnsStatePath -StatePath $StatePath)
    }

    $isRestore = $Restore -or $Undo -or ($Action -eq 'Restore')
    if ($isRestore) {
        return (Restore-KaanDnsState -StatePath $StatePath -DryRun:$DryRun)
    }

    if ($null -ne $Adapters -and $null -ne $DohServerAddresses) {
        return (Save-KaanDnsState `
            -Adapters $Adapters `
            -DohServerAddresses $DohServerAddresses `
            -ConfigureBrowsers $ConfigureBrowsers `
            -IncludeStrictNoLeak $IncludeStrictNoLeak `
            -StatePath $StatePath `
            -DryRun:$DryRun)
    }

    if ($Action -eq 'Save' -or (-not $Action -and -not $isRestore)) {
        if (-not $Adapters) {
            $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
            $Adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Up" -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
        }
        if (-not $DohServerAddresses) {
            $DohServerAddresses = @("1.1.1.1", "1.0.0.1", "9.9.9.9", "149.112.112.112")
        }
        if (@($Adapters).Count -gt 0) {
            return (Save-KaanDnsState `
                -Adapters $Adapters `
                -DohServerAddresses $DohServerAddresses `
                -ConfigureBrowsers $ConfigureBrowsers `
                -IncludeStrictNoLeak $IncludeStrictNoLeak `
                -StatePath $StatePath `
                -DryRun:$DryRun)
        }
    }

    Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "Set-KaanDnsState: Gerekli bagdastirici veya DoH parametreleri belirtilmedi."
    return $false
}
