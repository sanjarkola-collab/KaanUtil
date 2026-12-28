function Get-KaanWindowsUpdateProfileStatus {
    <#
    .SYNOPSIS
        Mevcut Windows Update politika ve servis durumunu salt-okunur olarak siniflandirir.
    .PARAMETER RegistryReader
        Birim testleri icin istege bagli ozel kayit defteri okuyucu scriptblock (SubKeyPath, ValueName).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [scriptblock]$RegistryReader
    )

    $readValue = if ($null -ne $RegistryReader) {
        $RegistryReader
    } else {
        {
            param([string]$SubKeyPath, [string]$ValueName)
            $key = $null
            try {
                $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($SubKeyPath, $false)
                if ($null -eq $key) { return $null }
                return $key.GetValue($ValueName, $null)
            } catch {
                return $null
            } finally {
                if ($null -ne $key) { $key.Dispose() }
            }
        }
    }

    $auPath = 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
    $wuPath = 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $svcPath = 'SYSTEM\CurrentControlSet\Services\wuauserv'

    $noAutoUpdate = & $readValue $auPath 'NoAutoUpdate'
    $auOptions = & $readValue $auPath 'AUOptions'
    $deferFeature = & $readValue $wuPath 'DeferFeatureUpdatesPeriodInDays'
    $deferQuality = & $readValue $wuPath 'DeferQualityUpdatesPeriodInDays'
    $excludeDrivers = & $readValue $wuPath 'ExcludeWUDriversInQualityUpdate'
    $wuauservStart = & $readValue $svcPath 'Start'

    if ($noAutoUpdate -eq 1 -or $wuauservStart -eq 4) {
        return [pscustomobject]@{
            Profile = 'Disabled'
            Label   = 'Devre Dışı'
            Tone    = 'Warning'
            Detail  = 'Otomatik güncellemeler veya wuauserv servisi devre dışı'
        }
    }

    if ($deferFeature -eq 365 -and $excludeDrivers -eq 1) {
        return [pscustomobject]@{
            Profile = 'Recommended'
            Label   = 'Önerilen (Güvenlik)'
            Tone    = 'Success'
            Detail  = 'Özellik +365 gün · Kalite +4 gün · Sürücüler hariç'
        }
    }

    if ($null -ne $deferFeature -or $null -ne $deferQuality -or $null -ne $excludeDrivers -or $null -ne $auOptions) {
        return [pscustomobject]@{
            Profile = 'Custom'
            Label   = 'Özel / Yönetilen'
            Tone    = 'Accent'
            Detail  = 'Özel Windows Update politikası etkin'
        }
    }

    return [pscustomobject]@{
        Profile = 'Default'
        Label   = 'Windows Varsayılanı'
        Tone    = 'Muted'
        Detail  = 'Standart Windows Update ayarları aktif'
    }
}

function Update-KaanUpdatesStatusBadge {
    <#
    .SYNOPSIS
        Guncellemeler sekmesi basligindaki canli aktif profil rozetini gunceller.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'UI-only read-only status badge refresh with no OS state mutation.')]
    param()

    if ($null -eq $sync -or $null -eq $sync.Form) { return }
    if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
        if (-not (Test-WinUtilUIAlive)) { return }
    }

    $status = Get-KaanWindowsUpdateProfileStatus
    $fgKey = switch ($status.Tone) {
        'Success' { 'SuccessGlowColor' }
        'Warning' { 'WarningGlowColor' }
        'Accent'  { 'AccentNeonColor' }
        default   { 'MainForegroundColor' }
    }
    $borderKey = switch ($status.Tone) {
        'Success' { 'SuccessGlowColor' }
        'Warning' { 'WarningGlowColor' }
        'Accent'  { 'AccentNeonColor' }
        default   { 'BorderColor' }
    }
    $labelText = "Aktif Profil: $($status.Label)"
    $detailText = [string]$status.Detail

    $applyUi = {
        param([string]$LabelText, [string]$DetailText, [string]$FgKey, [string]$BorderKey)
        if ($null -eq $sync -or $null -eq $sync.Form) { return }
        $border = $sync.Form.FindName('WPFUpdatesActiveStatus')
        $label = $sync.Form.FindName('WPFUpdatesActiveStatusText')
        if ($null -ne $label) {
            $label.Text = $LabelText
            if ($label -is [System.Windows.FrameworkElement]) {
                $label.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $FgKey)
            }
        }
        if ($null -ne $border) {
            $border.ToolTip = $DetailText
            if ($border -is [System.Windows.FrameworkElement]) {
                $border.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $BorderKey)
            }
        }
    }

    $dispatcher = $sync.Form.Dispatcher
    if ($null -eq $dispatcher -or $dispatcher.CheckAccess()) {
        & $applyUi $labelText $detailText $fgKey $borderKey
    } elseif (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
        Invoke-WPFUIThread -Async -Parameters @{
            LabelText  = $labelText
            DetailText = $detailText
            FgKey      = $fgKey
            BorderKey  = $borderKey
        } -ScriptBlock {
            param([string]$LabelText, [string]$DetailText, [string]$FgKey, [string]$BorderKey)
            if ($null -eq $sync -or $null -eq $sync.Form) { return }
            $border = $sync.Form.FindName('WPFUpdatesActiveStatus')
            $label = $sync.Form.FindName('WPFUpdatesActiveStatusText')
            if ($null -ne $label) {
                $label.Text = $LabelText
                if ($label -is [System.Windows.FrameworkElement]) {
                    $label.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, $FgKey)
                }
            }
            if ($null -ne $border) {
                $border.ToolTip = $DetailText
                if ($border -is [System.Windows.FrameworkElement]) {
                    $border.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $BorderKey)
                }
            }
        }
    } else {
        $null = $dispatcher.BeginInvoke([action]{ & $applyUi $labelText $detailText $fgKey $borderKey })
    }
}
