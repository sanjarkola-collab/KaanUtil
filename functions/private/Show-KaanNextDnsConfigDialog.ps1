function Show-KaanNextDnsConfigDialog {
    <#
    .SYNOPSIS
        Kullanicidan NextDNS Profil ID, Cihaz Adi ve API Anahtarini guvenli DPAPI kasasina kaydetmek icin pencere acar.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS Profil ve API ayar penceresi acilacak."
        }
        return $true
    }

    $current = Get-KaanNextDnsConfig
    $hasGuiForm = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $null -ne $syncRef['Form'])

    if ($hasGuiForm -and (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue)) {
        $dialogResult = Invoke-WPFUIThread -PassThru -Parameters @{ Current = $current } -ScriptBlock {
            param($Current)

            $win = New-Object System.Windows.Window
            $win.Title = "NextDNS Profil & API Ayarlari (Yerel DPAPI)"
            $win.Width = 460
            $win.Height = 330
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
            $inputBg = & $pickBrush 'ComboBoxBackgroundColor' '#232B3A'
            $inputFg = & $pickBrush 'MainForegroundColor' '#EDF2F7'
            $inputBorder = & $pickBrush 'CardBorderColor' '#2D3748'

            $panel = New-Object System.Windows.Controls.StackPanel
            $panel.Margin = New-Object System.Windows.Thickness(18)

            $makeLabel = {
                param([string]$Text)
                $lbl = New-Object System.Windows.Controls.TextBlock
                $lbl.Text = $Text
                $lbl.TextWrapping = [System.Windows.TextWrapping]::Wrap
                $lbl.Margin = New-Object System.Windows.Thickness(0, 6, 0, 4)
                $lbl
            }

            $curProfileId = if ($null -ne $Current -and $null -ne $Current.PSObject.Properties['ProfileId']) { [string]$Current.ProfileId } else { '' }
            $curDeviceName = if ($null -ne $Current -and $null -ne $Current.PSObject.Properties['DeviceName']) { [string]$Current.DeviceName } else { '' }
            $curHasApiKey = ($null -ne $Current -and $null -ne $Current.PSObject.Properties['HasApiKey'] -and [bool]$Current.HasApiKey)

            $panel.Children.Add((& $makeLabel "NextDNS Profil ID (orn: a1b2c3):")) | Out-Null
            $profileBox = New-Object System.Windows.Controls.TextBox
            $profileBox.Height = 30
            $profileBox.Padding = New-Object System.Windows.Thickness(8, 4, 8, 4)
            $profileBox.Text = $curProfileId
            $profileBox.Background = $inputBg
            $profileBox.Foreground = $inputFg
            $profileBox.BorderBrush = $inputBorder
            $panel.Children.Add($profileBox) | Out-Null

            $panel.Children.Add((& $makeLabel "Cihaz Adi (istege bagli, ornek: $env:COMPUTERNAME):")) | Out-Null
            $deviceBox = New-Object System.Windows.Controls.TextBox
            $deviceBox.Height = 30
            $deviceBox.Padding = New-Object System.Windows.Thickness(8, 4, 8, 4)
            $deviceBox.Text = $curDeviceName
            $deviceBox.Background = $inputBg
            $deviceBox.Foreground = $inputFg
            $deviceBox.BorderBrush = $inputBorder
            $panel.Children.Add($deviceBox) | Out-Null

            $apiHint = if ($curHasApiKey) {
                "NextDNS API Anahtari (Mevcut: Kayitli DPAPI - degistirmek istemiyorsaniz bos birakin):"
            } else {
                "NextDNS API Anahtari (my.nextdns.io/account - yalnizca yerel DPAPI kasasina kaydedilir):"
            }
            $panel.Children.Add((& $makeLabel $apiHint)) | Out-Null
            $apiBox = New-Object System.Windows.Controls.PasswordBox
            $apiBox.Height = 30
            $apiBox.Padding = New-Object System.Windows.Thickness(8, 4, 8, 4)
            $apiBox.Background = $inputBg
            $apiBox.Foreground = $inputFg
            $apiBox.BorderBrush = $inputBorder
            $panel.Children.Add($apiBox) | Out-Null

            $btnRow = New-Object System.Windows.Controls.StackPanel
            $btnRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
            $btnRow.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
            $btnRow.Margin = New-Object System.Windows.Thickness(0, 16, 0, 0)

            $okBtn = New-Object System.Windows.Controls.Button
            $okBtn.Content = "Kaydet"
            $okBtn.Width = 96
            $okBtn.Height = 30
            $okBtn.IsDefault = $true
            $okBtn.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
            $okBtn.Add_Click({
                $w = [System.Windows.Window]::GetWindow($args[0])
                if ($null -ne $w) { $w.DialogResult = $true }
            })

            $cancelBtn = New-Object System.Windows.Controls.Button
            $cancelBtn.Content = "İptal"
            $cancelBtn.Width = 84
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
            $profileBox.Focus() | Out-Null

            if ($win.ShowDialog() -eq $true) {
                return [pscustomobject]@{
                    Accepted   = $true
                    ProfileId  = $profileBox.Text
                    DeviceName = $deviceBox.Text
                    ApiKey     = $apiBox.Password
                }
            }
            return $null
        }

        if ($null -eq $dialogResult -or $dialogResult.Accepted -ne $true) {
            return $false
        }

        $saveParams = @{
            ProfileId  = [string]$dialogResult.ProfileId
            DeviceName = [string]$dialogResult.DeviceName
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$dialogResult.ApiKey)) {
            $saveParams['ApiKey'] = [string]$dialogResult.ApiKey
        }
        $saved = Set-KaanNextDnsConfig @saveParams
        if ($saved -and [string]::IsNullOrWhiteSpace([string]$saveParams.ProfileId) -and ($saveParams.ContainsKey('ApiKey') -or $current.HasApiKey)) {
            $profiles = @(Get-KaanNextDnsProfiles)
            if ($profiles.Count -ge 1 -and -not [string]::IsNullOrWhiteSpace([string]$profiles[0].id)) {
                $discoveredId = [string]$profiles[0].id
                $discoveredName = [string]$profiles[0].name
                $saved = Set-KaanNextDnsConfig -ProfileId $discoveredId -DeviceName $saveParams.DeviceName
                if ($saved -and (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue)) {
                    Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "NextDNS API uzerinden ilk profil otomatik secildi: $discoveredName ($discoveredId)."
                }
            }
        }
        return $saved
    }

    if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        $inputProfileId = Read-Host "  NextDNS Profil ID [$($current.ProfileId)]"
        if ([string]::IsNullOrWhiteSpace($inputProfileId)) { $inputProfileId = $current.ProfileId }
        $dName = Read-Host "  Cihaz Adi [$($current.DeviceName)]"
        if ([string]::IsNullOrWhiteSpace($dName)) { $dName = $current.DeviceName }
        $secKey = Read-Host "  NextDNS API Anahtari (bos birakilirsa mevcut korunur)" -AsSecureString
        $plainKey = ''
        if ($null -ne $secKey -and $secKey.Length -gt 0) {
            $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secKey)
            try { $plainKey = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) }
            finally { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
        }
        $saveParams = @{ ProfileId = $inputProfileId; DeviceName = $dName }
        if (-not [string]::IsNullOrWhiteSpace($plainKey)) { $saveParams['ApiKey'] = $plainKey }
        $saved = Set-KaanNextDnsConfig @saveParams
        if ($saved -and [string]::IsNullOrWhiteSpace([string]$saveParams.ProfileId) -and ($saveParams.ContainsKey('ApiKey') -or $current.HasApiKey)) {
            $profiles = @(Get-KaanNextDnsProfiles)
            if ($profiles.Count -ge 1 -and -not [string]::IsNullOrWhiteSpace([string]$profiles[0].id)) {
                $discoveredId = [string]$profiles[0].id
                $discoveredName = [string]$profiles[0].name
                $saved = Set-KaanNextDnsConfig -ProfileId $discoveredId -DeviceName $saveParams.DeviceName
                if ($saved -and (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue)) {
                    Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "NextDNS API uzerinden ilk profil otomatik secildi: $discoveredName ($discoveredId)."
                }
            }
        }
        return $saved
    }

    if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
        Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Etkilesimsiz oturumda Set-KaanNextDnsConfig kullanin."
    }
    return $false
}
