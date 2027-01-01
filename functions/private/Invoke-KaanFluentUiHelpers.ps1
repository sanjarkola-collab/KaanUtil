function Update-KaanNetworkCardBadges {
    <#
    .SYNOPSIS
        WPFTab7 icindeki DPI ve Sifreli DNS kart rozetlerini arka planda salt-okunur gunceller.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Updates WPF UI badge text only; zero OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Updates multiple UI badges in one call.')]
    [CmdletBinding()]
    param([switch]$Synchronous)

    $probeScript = {
        $dpiText = 'Durum: Kapalı'
        $dnsText = 'DNS: Sistem'
        try {
            $zap = Get-Service -Name 'ZapretDPI_KaanSuite' -ErrorAction SilentlyContinue
            $gdp = Get-Service -Name 'GoodbyeDPI_KaanSuite' -ErrorAction SilentlyContinue
            if ($zap -and $zap.Status -eq 'Running') {
                $dpiText = 'Zapret (winws): Çalışıyor'
            } elseif ($gdp -and $gdp.Status -eq 'Running') {
                $dpiText = 'GoodbyeDPI: Çalışıyor'
            }
        } catch {
            Write-Verbose $_.Exception.Message
        }
        try {
            if (Get-Command -Name 'Get-KaanActiveDnsSummary' -ErrorAction SilentlyContinue) {
                $sum = Get-KaanActiveDnsSummary
                $dnsText = if ($sum.DohActive) { "DoH: $($sum.Provider)" } else { "DNS: $($sum.Provider)" }
            }
        } catch {
            Write-Verbose $_.Exception.Message
        }
        return [pscustomobject]@{ DpiText = $dpiText; DnsText = $dnsText }
    }

    if ($Synchronous -or -not (Get-Command -Name 'Invoke-WPFRunspace' -ErrorAction SilentlyContinue)) {
        $res = & $probeScript
        if ($null -ne $sync -and $null -ne $sync.WPFDpiStatusBadge) { $sync.WPFDpiStatusBadge.Text = $res.DpiText }
        if ($null -ne $sync -and $null -ne $sync.WPFDnsStatusBadge) { $sync.WPFDnsStatusBadge.Text = $res.DnsText }
        return
    }

    try {
        $null = Invoke-WPFRunspace -ScriptBlock {
            $dpiText = 'Durum: Kapalı'
            $dnsText = 'DNS: Sistem'
            try {
                $zap = Get-Service -Name 'ZapretDPI_KaanSuite' -ErrorAction SilentlyContinue
                $gdp = Get-Service -Name 'GoodbyeDPI_KaanSuite' -ErrorAction SilentlyContinue
                if ($zap -and $zap.Status -eq 'Running') { $dpiText = 'Zapret (winws): Çalışıyor' }
                elseif ($gdp -and $gdp.Status -eq 'Running') { $dpiText = 'GoodbyeDPI: Çalışıyor' }
            } catch {
                Write-Verbose $_.Exception.Message
            }
            try {
                if (Get-Command -Name 'Get-KaanActiveDnsSummary' -ErrorAction SilentlyContinue) {
                    $sum = Get-KaanActiveDnsSummary
                    $dnsText = if ($sum.DohActive) { "DoH: $($sum.Provider)" } else { "DNS: $($sum.Provider)" }
                }
            } catch {
                Write-Verbose $_.Exception.Message
            }
            Invoke-WPFUIThread -Async -Parameters @{ DpiText = $dpiText; DnsText = $dnsText } -ScriptBlock {
                param($DpiText, $DnsText)
                if ($null -ne $sync['WPFDpiStatusBadge']) { $sync['WPFDpiStatusBadge'].Text = $DpiText }
                if ($null -ne $sync['WPFDnsStatusBadge']) { $sync['WPFDnsStatusBadge'].Text = $DnsText }
            }
        }
    } catch {
        Write-Verbose "Network badge async probe skipped: $($_.Exception.Message)"
    }
}

function Update-KaanAtlasStatusBadges {
    <#
    .SYNOPSIS
        WPFTab8 AtlasOS bolumundeki canli durum seridini (derleme uyumlulugu, kurulu AtlasOS, kasa tipi) gunceller.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Updates WPF UI badge text only; zero OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Updates multiple UI badges in one call.')]
    [CmdletBinding()]
    param([switch]$Synchronous)

    $compute = {
        $prereq = if (Get-Command -Name 'Test-KaanAtlasPrerequisites' -ErrorAction SilentlyContinue) { Test-KaanAtlasPrerequisites } else { $null }
        $inst = if (Get-Command -Name 'Get-KaanAtlasInstallationStatus' -ErrorAction SilentlyContinue) { Get-KaanAtlasInstallationStatus } else { $null }
        $buildText = if ($prereq) {
            if ($prereq.BuildSupported) { "Derleme $($prereq.Build): Uyumlu (25H2/26H2)" } else { "Derleme $($prereq.Build): Uyumsuz (26200+ gerekir)" }
        } else { "Derleme: Bilinmiyor" }
        $atlasText = if ($inst -and $inst.IsInstalled) { $inst.BadgeText } else { "AtlasOS: Kurulu Değil" }
        $chassisText = if ($prereq -and $prereq.IsLaptop) {
            if ($prereq.PluggedIn) { "Sistem: Dizüstü (AC Takılı)" } else { "Sistem: Dizüstü (Pilde — Koruma Açık)" }
        } else { "Sistem: Masaüstü" }
        $prereqLine = if ($prereq) {
            if ($prereq.Passed) { "Ön kontroller tamamlandı: Kuruluma hazır (Build $($prereq.Build))." }
            else { "Eksikler: " + ($prereq.Issues -join " | ") }
        } else { "Ön kontrol modülü yüklenemedi." }
        return [pscustomobject]@{ BuildText = $buildText; AtlasText = $atlasText; ChassisText = $chassisText; PrereqLine = $prereqLine }
    }

    if ($Synchronous -or -not (Get-Command -Name 'Invoke-WPFRunspace' -ErrorAction SilentlyContinue)) {
        $res = & $compute
        if ($null -ne $sync) {
            if ($null -ne $sync['WPFAtlasBuildBadge']) { $sync['WPFAtlasBuildBadge'].Text = $res.BuildText }
            if ($null -ne $sync['WPFAtlasInstalledBadge']) { $sync['WPFAtlasInstalledBadge'].Text = $res.AtlasText }
            if ($null -ne $sync['WPFAtlasChassisBadge']) { $sync['WPFAtlasChassisBadge'].Text = $res.ChassisText }
            if ($null -ne $sync['WPFAtlasPrereqSummary']) { $sync['WPFAtlasPrereqSummary'].Text = $res.PrereqLine }
        }
        if ($Synchronous) { return $res }
        return
    }

    try {
        $null = Invoke-WPFRunspace -ScriptBlock {
            $prereq = if (Get-Command -Name 'Test-KaanAtlasPrerequisites' -ErrorAction SilentlyContinue) { Test-KaanAtlasPrerequisites } else { $null }
            $inst = if (Get-Command -Name 'Get-KaanAtlasInstallationStatus' -ErrorAction SilentlyContinue) { Get-KaanAtlasInstallationStatus } else { $null }
            $buildText = if ($prereq) {
                if ($prereq.BuildSupported) { "Derleme $($prereq.Build): Uyumlu (25H2/26H2)" } else { "Derleme $($prereq.Build): Uyumsuz (26200+ gerekir)" }
            } else { "Derleme: Bilinmiyor" }
            $atlasText = if ($inst -and $inst.IsInstalled) { $inst.BadgeText } else { "AtlasOS: Kurulu Değil" }
            $chassisText = if ($prereq -and $prereq.IsLaptop) {
                if ($prereq.PluggedIn) { "Sistem: Dizüstü (AC Takılı)" } else { "Sistem: Dizüstü (Pilde — Koruma Açık)" }
            } else { "Sistem: Masaüstü" }
            $prereqLine = if ($prereq) {
                if ($prereq.Passed) { "Ön kontroller tamamlandı: Kuruluma hazır (Build $($prereq.Build))." }
                else { "Eksikler: " + ($prereq.Issues -join " | ") }
            } else { "Ön kontrol modülü yüklenemedi." }
            if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                Invoke-WPFUIThread -Async -Parameters @{
                    BuildText   = $buildText
                    AtlasText   = $atlasText
                    ChassisText = $chassisText
                    PrereqLine  = $prereqLine
                } -ScriptBlock {
                    param($BuildText, $AtlasText, $ChassisText, $PrereqLine)
                    if ($null -ne $sync['WPFAtlasBuildBadge']) { $sync['WPFAtlasBuildBadge'].Text = $BuildText }
                    if ($null -ne $sync['WPFAtlasInstalledBadge']) { $sync['WPFAtlasInstalledBadge'].Text = $AtlasText }
                    if ($null -ne $sync['WPFAtlasChassisBadge']) { $sync['WPFAtlasChassisBadge'].Text = $ChassisText }
                    if ($null -ne $sync['WPFAtlasPrereqSummary']) { $sync['WPFAtlasPrereqSummary'].Text = $PrereqLine }
                }
            }
        }
    } catch {
        Write-Verbose "AtlasOS badge async probe skipped: $($_.Exception.Message)"
    }
}

function Invoke-KaanFluentUiButton {
    <#
    .SYNOPSIS
        Yeni 6-sekmeli Fluent UI dugmelerini (DPI karti, DNS karti, AtlasOS, Tools sub-nav, Ayarlar) yonlendirir.
        Eslenmeyen dugme icin $false dondurur.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Button)

    $isDryRun = ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($Button -cmatch '^WPFToolsNavFeatures') { Invoke-WPFTab 'WPFTab3BT'; return $true }
    if ($Button -cmatch '^WPFToolsNavAppx')     { Invoke-WPFTab 'WPFTab6BT'; return $true }
    if ($Button -cmatch '^WPFToolsNavUpdates')  { Invoke-WPFTab 'WPFTab4BT'; return $true }
    if ($Button -cmatch '^WPFToolsNavIso')      { Invoke-WPFTab 'WPFTab5BT'; return $true }

    switch ($Button) {
        'WPFWin32PriorityApply' {
            $mode = if ($sync.WPFWin32PriorityCombo -and $sync.WPFWin32PriorityCombo.SelectedItem) { [string]$sync.WPFWin32PriorityCombo.SelectedItem.Tag } else { 'BalancedGaming' }
            Start-WinUtilJob -Name "Win32PrioritySeparation ($mode)" -Parameters @{ Mode = $mode; IsDry = $isDryRun } -ScriptBlock {
                param($Mode, $IsDry)
                $res = Set-KaanWin32PrioritySeparation -Mode $Mode -DryRun:$IsDry
                if ($res -eq $false -or ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false)) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'Scheduler' -Message "Win32PrioritySeparation ($Mode) uygulanamadi."
                    throw "Win32PrioritySeparation ($Mode) uygulanamadi."
                }
            }
            return $true
        }
        'WPFRunDpcLatencyDiag' {
            Start-WinUtilJob -Name 'DPC / ISR Gecikme Özeti' -ScriptBlock {
                $dpc = if (Get-Command -Name 'Get-KaanDpcLatency' -ErrorAction SilentlyContinue) { Get-KaanDpcLatency } else { $null }
                $jit = if (Get-Command -Name 'Get-KaanHardwareLatencyMetrics' -ErrorAction SilentlyContinue) { Get-KaanHardwareLatencyMetrics -Samples 40 } else { $null }
                $msg = if ($dpc -or $jit) {
                    "DPC/ISR ve Zamanlayıcı Özeti tamamlandı. Ayrıntılar oturum günlüğünde (Ctrl+L)."
                } else {
                    "Ölçüm modülü bulunamadı."
                }
                Write-KaanUiLog -Level 'INFO' -Component 'Diagnostics' -Message $msg
            }
            return $true
        }

        'WPFSettingsCreateRestorePoint' {
            Start-WinUtilJob -Name 'Sistem Geri Yükleme Noktası' -Parameters @{ IsDry = $isDryRun } -ScriptBlock {
                param($IsDry)
                $res = Invoke-KaanRestorePoint -Description 'KaanUtil_Manuel_Yedek' -DryRun:$IsDry
                if ($res -eq $false -or ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false)) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'Backup' -Message 'Sistem Geri Yükleme Noktası oluşturulamadı.'
                    throw 'Sistem Geri Yükleme Noktası oluşturulamadı.'
                }
            }
            return $true
        }
        'WPFSettingsExportConfig' { Invoke-WPFImpex -type 'export'; return $true }
        'WPFSettingsImportConfig' { Invoke-WPFImpex -type 'import'; return $true }
        'WPFSettingsOpenLog' {
            if (Get-Command -Name 'Show-KaanSessionLogDialog' -ErrorAction SilentlyContinue) { Show-KaanSessionLogDialog }
            return $true
        }

        'WPFDpiApplyButton' {
            $engine = if ($sync.WPFDpiEngineCombo -and $sync.WPFDpiEngineCombo.SelectedItem) { [string]$sync.WPFDpiEngineCombo.SelectedItem.Tag } else { 'GoodbyeDPI' }
            $prof = if ($sync.WPFDpiProfileCombo -and $sync.WPFDpiProfileCombo.SelectedItem) { [string]$sync.WPFDpiProfileCombo.SelectedItem.Tag } else { 'TurkiyeGenel' }
            $useList = ($sync.WPFDpiHostlistToggle -and $sync.WPFDpiHostlistToggle.IsChecked -eq $true)
            $useGuard = ($sync.WPFKaanVpnGuardToggle -and $sync.WPFKaanVpnGuardToggle.IsChecked -eq $true)
            Start-WinUtilJob -Name "DPI ($engine - $prof)" -Parameters @{ Engine = $engine; Prof = $prof; UseList = $useList; UseGuard = $useGuard; IsDry = $isDryRun } -ScriptBlock {
                param($Engine, $Prof, $UseList, $UseGuard, $IsDry)
                $res = if ($Engine -eq 'Zapret') {
                    Invoke-KaanZapretDpi -DpiProfile $Prof -UseHostlist:$UseList -EnableVpnGuard:$UseGuard -DryRun:$IsDry
                } else {
                    Install-KaanGoodbyeDpi -DpiProfile $Prof -UseBlacklist:$UseList -EnableVpnGuard:$UseGuard -DryRun:$IsDry
                }
                Update-KaanNetworkCardBadges
                if ($res -eq $false -or ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false)) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'DPI' -Message "DPI ($Engine - $Prof) uygulanamadi."
                    throw "DPI ($Engine - $Prof) uygulanamadi."
                }
            }
            return $true
        }

        'WPFDnsApplyButton' {
            $provider = if ($sync.WPFDnsProviderCombo -and $sync.WPFDnsProviderCombo.SelectedItem) { [string]$sync.WPFDnsProviderCombo.SelectedItem.Tag } else { 'DHCP' }
            $mode = if ($sync.WPFDnsModeCombo -and $sync.WPFDnsModeCombo.SelectedItem) { [string]$sync.WPFDnsModeCombo.SelectedItem.Tag } else { 'NativeDoH' }
            Start-WinUtilJob -Name "DNS ($provider)" -Parameters @{ Provider = $provider; Mode = $mode; IsDry = $isDryRun } -ScriptBlock {
                param($Provider, $Mode, $IsDry)
                $res = Set-KaanEncryptedDns -Provider $Provider -Mode $Mode -DryRun:$IsDry
                Update-KaanNetworkCardBadges
                if ($res -eq $false -or ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false)) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'DNS' -Message "DNS ($Provider) uygulanamadi."
                    throw "DNS ($Provider) uygulanamadi."
                }
            }
            return $true
        }
        'WPFDnsResetButton' {
            Start-WinUtilJob -Name 'DNS DHCP Sıfırlama' -Parameters @{ IsDry = $isDryRun } -ScriptBlock {
                param($IsDry)
                $res = Set-KaanEncryptedDns -Provider 'DHCP' -DryRun:$IsDry
                Update-KaanNetworkCardBadges
                if ($res -eq $false -or ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false)) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'DNS' -Message 'DNS DHCP sıfırlama başarısız oldu.'
                    throw 'DNS DHCP sıfırlama başarısız oldu.'
                }
            }
            return $true
        }

        'WPFAtlasRefreshStatus' { $null = Update-KaanAtlasStatusBadges; return $true }
        'WPFAtlasCheckPrereqs'  { $null = Update-KaanAtlasStatusBadges; return $true }
        'WPFAtlasProfileDryRun' {
            $subs = [System.Collections.Generic.List[string]]::new()
            if ($sync.WPFAtlasModPowerTimer -and $sync.WPFAtlasModPowerTimer.IsChecked -eq $true) { $subs.Add('AtlasPowerTimer') }
            if ($sync.WPFAtlasModLatency -and $sync.WPFAtlasModLatency.IsChecked -eq $true) { $subs.Add('AtlasLatencyHardware') }
            if ($sync.WPFAtlasModPrivacy -and $sync.WPFAtlasModPrivacy.IsChecked -eq $true) { $subs.Add('AtlasPrivacyTelemetry') }
            if ($sync.WPFAtlasModUsability -and $sync.WPFAtlasModUsability.IsChecked -eq $true) { $subs.Add('AtlasUsability') }
            $secWu = ($sync.WPFAtlasOptSecurityUpdates -and $sync.WPFAtlasOptSecurityUpdates.IsChecked -eq $true)
            $disVbs = ($sync.WPFAtlasOptDisableVbs -and $sync.WPFAtlasOptDisableVbs.IsChecked -eq $true)
            if ($subs.Count -eq 0 -and -not $disVbs) {
                Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message 'Önizleme için en az bir AtlasOS alt modülü veya opsiyonel ayar seçin.'
                return $true
            }
            Start-WinUtilJob -Name 'AtlasOS Profil Önizleme (DryRun)' -Parameters @{ Subs = $subs.ToArray(); SecWu = $secWu; DisVbs = $disVbs } -ScriptBlock {
                param($Subs, $SecWu, $DisVbs)
                $res = Invoke-KaanAtlasProfile -Submodules $Subs -SecurityUpdatesOnly:$SecWu -ConfirmDisableVbs:$DisVbs -DryRun
                if ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'AtlasProfile' -Message 'AtlasOS önizleme başarısız oldu.'
                    throw 'AtlasOS önizleme başarısız oldu.'
                }
            }
            return $true
        }
        'WPFAtlasProfileApply' {
            $subs = [System.Collections.Generic.List[string]]::new()
            if ($sync.WPFAtlasModPowerTimer -and $sync.WPFAtlasModPowerTimer.IsChecked -eq $true) { $subs.Add('AtlasPowerTimer') }
            if ($sync.WPFAtlasModLatency -and $sync.WPFAtlasModLatency.IsChecked -eq $true) { $subs.Add('AtlasLatencyHardware') }
            if ($sync.WPFAtlasModPrivacy -and $sync.WPFAtlasModPrivacy.IsChecked -eq $true) { $subs.Add('AtlasPrivacyTelemetry') }
            if ($sync.WPFAtlasModUsability -and $sync.WPFAtlasModUsability.IsChecked -eq $true) { $subs.Add('AtlasUsability') }
            $secWu = ($sync.WPFAtlasOptSecurityUpdates -and $sync.WPFAtlasOptSecurityUpdates.IsChecked -eq $true)
            $disVbs = ($sync.WPFAtlasOptDisableVbs -and $sync.WPFAtlasOptDisableVbs.IsChecked -eq $true)
            if ($subs.Count -eq 0 -and -not $disVbs) {
                Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message 'Uygulamak için en az bir AtlasOS alt modülü veya opsiyonel ayar seçin.'
                return $true
            }
            Start-WinUtilJob -Name 'AtlasOS Güvenli Profil' -Parameters @{ Subs = $subs.ToArray(); SecWu = $secWu; DisVbs = $disVbs; IsDry = $isDryRun } -ScriptBlock {
                param($Subs, $SecWu, $DisVbs, $IsDry)
                $res = Invoke-KaanAtlasProfile -Submodules $Subs -SecurityUpdatesOnly:$SecWu -ConfirmDisableVbs:$DisVbs -DryRun:$IsDry
                Update-KaanAtlasStatusBadges
                if ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'AtlasProfile' -Message 'AtlasOS güvenli profil uygulanamadı.'
                    throw 'AtlasOS güvenli profil uygulanamadı.'
                }
            }
            return $true
        }
        'WPFAtlasProfileUndo' {
            $subs = [System.Collections.Generic.List[string]]::new()
            if ($sync.WPFAtlasModPowerTimer -and $sync.WPFAtlasModPowerTimer.IsChecked -eq $true) { $subs.Add('AtlasPowerTimer') }
            if ($sync.WPFAtlasModLatency -and $sync.WPFAtlasModLatency.IsChecked -eq $true) { $subs.Add('AtlasLatencyHardware') }
            if ($sync.WPFAtlasModPrivacy -and $sync.WPFAtlasModPrivacy.IsChecked -eq $true) { $subs.Add('AtlasPrivacyTelemetry') }
            if ($sync.WPFAtlasModUsability -and $sync.WPFAtlasModUsability.IsChecked -eq $true) { $subs.Add('AtlasUsability') }
            if ($subs.Count -eq 0) {
                $subs.AddRange([string[]]@('AtlasPowerTimer', 'AtlasLatencyHardware', 'AtlasPrivacyTelemetry', 'AtlasUsability'))
            }
            Start-WinUtilJob -Name 'AtlasOS Profil Geri Alma' -Parameters @{ Subs = $subs.ToArray(); IsDry = $isDryRun } -ScriptBlock {
                param($Subs, $IsDry)
                $res = Invoke-KaanAtlasProfile -Submodules $Subs -Undo -ConfirmDisableVbs:$true -DryRun:$IsDry
                Update-KaanAtlasStatusBadges
                if ($null -ne $res -and $null -ne $res.PSObject.Properties['Success'] -and $res.Success -eq $false) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'AtlasProfile' -Message 'AtlasOS profil geri alma başarısız oldu.'
                    throw 'AtlasOS profil geri alma başarısız oldu.'
                }
            }
            return $true
        }
        'WPFAtlasLaunchManager' {
            Start-WinUtilJob -Name 'Resmi AtlasOS Manager' -Parameters @{ IsDry = $isDryRun } -ScriptBlock {
                param($IsDry)
                $res = Invoke-KaanAtlasManager -DryRun:$IsDry
                if ($res -and -not $res.Success) {
                    Write-KaanUiLog -Level 'ERROR' -Component 'AtlasManager' -Message $res.Message
                    throw $res.Message
                }
            }
            return $true
        }
        default { return $false }
    }
}
