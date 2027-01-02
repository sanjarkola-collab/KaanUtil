function Invoke-KaanLegacyCleanup {
    <#
    .SYNOPSIS
        Eski/bozuk DNS ve DPI kalintilarini temizler: DoHPolicy=3 -> 2, yetim WinDivert servisleri, tunel DNS kilitleri.
    .DESCRIPTION
        Uc kalinti sinifini giderir:

        1. DoHPolicy = 3 (No-Leak) KALINTISI
           Deger 3 duz metin UDP/53'u kapatir. Proton gibi WireGuard tabanli
           VPN'ler tunel DNS'ini duz metin surer; tunel acikken 3 degeri ad
           cozumlemesini TAMAMEN durdurur. Onceki surumlerden kalan 3 degeri
           2'ye (Allow + auto-upgrade) cekilir - sifreleme korunur, tunel calisir.

        2. YETIM DPI SERVISLERI
           GoodbyeDPI/WinDivert servisi KAYITLI ama ikili dosyasi SILINMIS
           olabilir. Bu durumda servis her acilista basarisiz olur ve WFP
           katmaninda yarim kayit birakir. YALNIZCA ikili dosyasi GERCEKTEN
           bulunamayan servisler kaldirilir - calisan bir kurulum ASLA silinmez.

        3. TUNEL KARTLARINDA STATIK DNS
           wintun/wgproton/TAP kartlarina statik DNS enjekte edilmisse VPN
           kapandiktan sonra cozumleme kirilir. Tunel kartlari DNS'ini
           tunelden almalidir; statik atama DHCP'ye dondurulur.

        GERI ALMA: Degistirilen her deger, degisiklikten ONCE
        %ProgramData%\KaanToolbox\state\legacy-cleanup.json dosyasina alinir.
        Durum kaydi yazilamazsa HICBIR SEY yapilmaz. -Undo tam simetrik doner.
    .PARAMETER Undo
        Kayitli onceki durumu geri yukler.
    .PARAMETER DryRun
        Hicbir degisiklik yapmadan ne yapilacagini raporlar.
    .OUTPUTS
        [pscustomobject] Changed, Skipped, Items
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\legacy-cleanup.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $dnsClientPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"

    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "LegacyCleanup" -Message "Geri alma kaydi yok; degisiklik yapilmadi."
            return [pscustomobject]@{ Changed = 0; Skipped = 0; Items = @() }
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "LegacyCleanup")) {
            return [pscustomobject]@{ Changed = 0; Skipped = 0; Items = @(); Blocked = $true }
        }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "LegacyCleanup" -Message "Geri alma kaydi okunamadi: $($_.Exception.Message)"
            return [pscustomobject]@{ Changed = 0; Skipped = 0; Items = @() }
        }

        $restored = 0
        # A restore that failed was counted as restored and the record deleted anyway
        $failedRestores = 0
        if ($null -ne $saved.DoHPolicy -and $saved.DoHPolicy.Changed -eq $true) {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "LegacyCleanup" -Message "[DryRun] DoHPolicy eski degerine dondurulecek: $($saved.DoHPolicy.Previous)"
            } else {
                $policyRestored = if ([bool]$saved.DoHPolicy.Existed) {
                    Set-KaanRegistry -Path $dnsClientPath -Name "DoHPolicy" -Type "DWord" -Value ([int]$saved.DoHPolicy.Previous) -Owner "LegacyCleanup"
                } else {
                    Set-KaanRegistry -Path $dnsClientPath -Name "DoHPolicy" -Value "<RemoveEntry>" -Owner "LegacyCleanup"
                }
                if ($policyRestored -is [bool] -and -not $policyRestored) {
                    $failedRestores++
                } else {
                    $restored++
                }
            }
        }

        # Tunel DNS: kaydedilen statik sunucular geri yazilir.
        foreach ($item in @($saved.TunnelDns)) {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "LegacyCleanup" -Message "[DryRun] Tunel DNS geri yazilacak: $($item.Alias) -> $($item.Servers -join ',')"
                continue
            }
            try {
                Set-DnsClientServerAddress -InterfaceIndex ([int]$item.InterfaceIndex) -ServerAddresses @($item.Servers) -ErrorAction Stop
                $restored++
            } catch {
                $failedRestores++
                Write-KaanUiLog -Level "WARN" -Component "LegacyCleanup" -Message "Tunel DNS geri yazilamadi ($($item.Alias)): $($_.Exception.Message)"
            }
        }

        # Kaldirilan yetim servisler GERI YUKLENMEZ: ikili dosyalari zaten YOKTU,
        # yeniden kaydetmek ayni bozuk durumu geri getirirdi. Bu bilinclidir ve
        # kullaniciya bildirilir.
        if (@($saved.RemovedServices).Count -gt 0) {
            Write-KaanUiLog -Level "INFO" -Component "LegacyCleanup" -Message "Kaldirilan yetim servisler geri yuklenmez (ikili dosyalari zaten yoktu): $(@($saved.RemovedServices) -join ', ')"
        }

        if (-not $isDryRun) {
            if ($failedRestores -gt 0) {
                Write-KaanUiLog -Level "WARN" -Component "LegacyCleanup" -Message "Kalinti temizligi kismen geri alindi: $failedRestores oge geri yuklenemedi; kayit korundu."
            } else {
                Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
                Write-KaanUiLog -Level "SUCCESS" -Component "LegacyCleanup" -Message "Kalinti temizligi geri alindi ($restored oge)."
            }
        }
        return [pscustomobject]@{ Changed = $restored; Skipped = 0; Items = @(); Success = ($failedRestores -eq 0) }
    }

    # ---------------- Tespit ----------------
    Write-KaanUiLog -Level "INFO" -Component "LegacyCleanup" -Message "Eski DNS/DPI kalintilari taraniyor (DryRun=$isDryRun)..."

    $planned = [System.Collections.Generic.List[string]]::new()

    # 1) DoHPolicy
    $currentPolicy = $null
    try { $currentPolicy = (Get-ItemProperty -Path $dnsClientPath -Name "DoHPolicy" -ErrorAction SilentlyContinue).DoHPolicy } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "LegacyCleanup" -Message "DoHPolicy okunamadi: $($_.Exception.Message)"
    }
    $fixPolicy = ($null -ne $currentPolicy -and [int]$currentPolicy -eq 3)
    if ($fixPolicy) { $planned.Add("DoHPolicy 3 -> 2") }

    # 2) Yetim DPI servisleri: YALNIZCA ikili dosyasi bulunamayanlar.
    $orphanServices = @()
    foreach ($svcName in @('GoodbyeDPI', 'WinDivert', 'WinDivert14', 'zapret', 'winws')) {
        try {
            $svc = Get-CimInstance -ClassName Win32_Service -Filter "Name='$svcName'" -ErrorAction SilentlyContinue
            if (-not $svc) { continue }
            if ($null -ne $svc.PSObject.Properties['State'] -and [string]$svc.State -ieq 'Running') { continue }
            $binPath = [string]$svc.PathName
            if ([string]::IsNullOrWhiteSpace($binPath)) { continue }
            # Yol tirnak, kernel prefix (\??\, \SystemRoot\), ortam degiskeni ve argumanlardan ayiklanir.
            $exe = $binPath.Trim()
            if ($exe.StartsWith('"')) { $exe = $exe.Substring(1, [Math]::Max(0, $exe.IndexOf('"', 1) - 1)) }
            else { $exe = ($exe -split '\s+')[0] }
            $exe = [Environment]::ExpandEnvironmentVariables($exe)
            if ($exe.StartsWith('\??\', [StringComparison]::Ordinal)) {
                $exe = $exe.Substring(4)
            } elseif ($exe -cmatch '^(?i)\\SystemRoot\\') {
                $exe = Join-Path $env:SystemRoot ($exe.Substring(12))
            } elseif ($exe -cmatch '^(?i)System32\\') {
                $exe = Join-Path $env:SystemRoot $exe
            }
            if (-not [string]::IsNullOrWhiteSpace($exe) -and -not (Test-Path -LiteralPath $exe)) {
                $orphanServices += $svcName
                $planned.Add("yetim servis kaldir: $svcName (ikili yok: $exe)")
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "LegacyCleanup" -Message "Servis incelenemedi ($svcName): $($_.Exception.Message)"
        }
    }

    # 3) Tunel kartlarinda statik DNS
    $tunnelDnsResidue = @()
    $rxTunnel = [regex]::new('WireGuard|OpenVPN|TAP-Windows|Wintun|wgproton|ProtonVPN|Mullvad', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    try {
        foreach ($adapter in @(Get-NetAdapter -ErrorAction Stop)) {
            $isTunnel = $rxTunnel.IsMatch([string]$adapter.InterfaceDescription) -or $rxTunnel.IsMatch([string]$adapter.Name)
            if (-not $isTunnel) { continue }
            $hasStaticDns = $true
            if ($null -ne $adapter.PSObject.Properties['InterfaceGuid'] -and -not [string]::IsNullOrWhiteSpace([string]$adapter.InterfaceGuid)) {
                $ifKey = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($adapter.InterfaceGuid)"
                if (Test-Path -LiteralPath $ifKey) {
                    $nsProp = Get-ItemProperty -LiteralPath $ifKey -Name 'NameServer' -ErrorAction SilentlyContinue
                    $nsVal = if ($nsProp -and $nsProp.PSObject.Properties['NameServer']) { [string]$nsProp.NameServer } else { '' }
                    $hasStaticDns = -not [string]::IsNullOrWhiteSpace($nsVal)
                }
            }
            if (-not $hasStaticDns) { continue }
            $dns = Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
            $servers = @($dns.ServerAddresses | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($servers.Count -gt 0) {
                $tunnelDnsResidue += [pscustomobject]@{ Alias = $adapter.Name; InterfaceIndex = $adapter.ifIndex; Servers = $servers }
                $planned.Add("tunel DNS temizle: $($adapter.Name) ($($servers -join ','))")
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "LegacyCleanup" -Message "Tunel kartlari taranamadi: $($_.Exception.Message)"
    }

    if ($planned.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "LegacyCleanup" -Message "Temizlenecek kalinti bulunamadi."
        return [pscustomobject]@{ Changed = 0; Skipped = 0; Items = @() }
    }

    if ($isDryRun) {
        foreach ($p in $planned) { Write-KaanUiLog -Level "INFO" -Component "LegacyCleanup" -Message "[DryRun] $p" }
        return [pscustomobject]@{ Changed = 0; Skipped = $planned.Count; Items = $planned.ToArray() }
    }

    # ---------------- Durum kaydi (degisiklikten ONCE) ----------------
    try {
        # The record is replayed with admin rights: its folder is hardened and an existing record
        # whose owner is not trusted is neither merged nor overwritten
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "LegacyCleanup")) { throw "Geri alma klasoru guvenli sekilde hazirlanamadi." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "LegacyCleanup")) { throw "Mevcut geri alma kaydinin sahibi guvenilir degil." }
        $doHRecord = [pscustomobject]@{ Changed = $fixPolicy; Existed = ($null -ne $currentPolicy); Previous = $currentPolicy }
        $serviceRecord = @($orphanServices)
        $tunnelRecord = @($tunnelDnsResidue)
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            # A later run sees only what is still left; overwriting the record lost what an earlier
            # run had changed (its DoHPolicy original, the tunnel DNS it cleared)
            $existing = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            if ($null -ne $existing.DoHPolicy -and $existing.DoHPolicy.Changed -eq $true) { $doHRecord = $existing.DoHPolicy }
            $serviceRecord = @(@($existing.RemovedServices) + $serviceRecord | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Select-Object -Unique)
            $knownTunnels = @($existing.TunnelDns | Where-Object { $null -ne $_ })
            $newTunnels = @($tunnelDnsResidue | Where-Object { $alias = [string]$_.Alias; @($knownTunnels | Where-Object { [string]$_.Alias -eq $alias }).Count -eq 0 })
            $tunnelRecord = @($knownTunnels + $newTunnels)
        }
        ([pscustomobject]@{
            Version         = 1
            UpdatedAt       = (Get-Date).ToString('o')
            DoHPolicy       = $doHRecord
            RemovedServices = $serviceRecord
            TunnelDns       = $tunnelRecord
        } | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "LegacyCleanup" -Message "Geri alma kaydi yazilamadi; HICBIR degisiklik yapilmadi: $($_.Exception.Message)"
        return [pscustomobject]@{ Changed = 0; Skipped = $planned.Count; Items = @() }
    }

    # ---------------- Uygulama ----------------
    $changed = 0
    $skipped = 0

    if ($fixPolicy) {
        $res = Set-KaanRegistry -Path $dnsClientPath -Name "DoHPolicy" -Type "DWord" -Value 2 -Owner "LegacyCleanup"
        if ($res -is [bool] -and -not $res) { $skipped++ } else {
            $changed++
            Write-KaanUiLog -Level "SUCCESS" -Component "LegacyCleanup" -Message "DoHPolicy 3 -> 2 (VPN tunelleriyle uyumlu)."
        }
    }

    # sc.exe from System32, judged by its exit code. '& sc.exe ... | Out-Null' took whatever PATH
    # found first and counted every call as removed: a native tool that fails does not throw.
    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    foreach ($svcName in $orphanServices) {
        $scResult = Invoke-KaanNativeTool -FilePath $scExe -Arguments @('delete', $svcName) -Component "LegacyCleanup" -What "Yetim servisi kaldirma ($svcName)"
        if ($null -ne $scResult -and $scResult.Success) {
            $changed++
            Write-KaanUiLog -Level "SUCCESS" -Component "LegacyCleanup" -Message "Yetim servis kaldirildi: $svcName"
        } elseif ($null -ne $scResult -and $scResult.ExitCode -eq 1060) {
            Write-KaanUiLog -Level "INFO" -Component "LegacyCleanup" -Message "Yetim servis zaten kaldirilmis: $svcName"
        } else {
            $skipped++
            $code = if ($null -ne $scResult) { $scResult.ExitCode } else { 'yok' }
            Write-KaanUiLog -Level "WARN" -Component "LegacyCleanup" -Message "Yetim servis kaldirilamadi ($svcName), sc.exe kodu: $code"
        }
    }

    foreach ($item in $tunnelDnsResidue) {
        try {
            # ResetServerAddresses: kart DNS'ini tunelden/DHCP'den almaya doner.
            Set-DnsClientServerAddress -InterfaceIndex $item.InterfaceIndex -ResetServerAddresses -ErrorAction Stop
            $changed++
            Write-KaanUiLog -Level "SUCCESS" -Component "LegacyCleanup" -Message "Tunel DNS kilidi kaldirildi: $($item.Alias)"
        } catch {
            $skipped++
            Write-KaanUiLog -Level "WARN" -Component "LegacyCleanup" -Message "Tunel DNS temizlenemedi ($($item.Alias)): $($_.Exception.Message)"
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "LegacyCleanup" -Message "Kalinti temizligi tamamlandi: $changed degisiklik, $skipped atlandi."
    return [pscustomobject]@{ Changed = $changed; Skipped = $skipped; Items = $planned.ToArray() }
}
