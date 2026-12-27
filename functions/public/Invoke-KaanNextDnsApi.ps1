function Get-KaanNextDnsConfigPath {
    <#
    .SYNOPSIS
        Yerel NextDNS DPAPI yapilandirma dosyasinin tam yolunu dondurur.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $base = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and -not [string]::IsNullOrWhiteSpace([string]$syncRef['winutildir'])) {
        [string]$syncRef['winutildir']
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        Join-Path $env:LOCALAPPDATA 'winutil'
    } else {
        Join-Path $env:TEMP 'kaanutil'
    }

    return (Join-Path $base 'nextdns-config.json')
}

function Get-KaanNextDnsConfig {
    <#
    .SYNOPSIS
        Yerel DPAPI kasasindan ve ortam degiskenlerinden NextDNS profil, cihaz adi ve API anahtari durumunu okur.
    .PARAMETER IncludeSecret
        Yalnizca API cagrilarinda kullanilmak uzere cozulmus ApiKey degerini donus nesnesine ekler.
    #>
    [CmdletBinding()]
    param(
        [switch]$IncludeSecret,
        [string]$ConfigPath
    )

    Add-Type -AssemblyName System.Security -ErrorAction SilentlyContinue

    $path = if (-not [string]::IsNullOrWhiteSpace($ConfigPath)) { $ConfigPath } else { Get-KaanNextDnsConfigPath }
    $fileObj = $null
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        try {
            $raw = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $fileObj = $raw | ConvertFrom-Json -ErrorAction Stop
            }
        } catch {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Yerel NextDNS yapilandirmasi okunamadi: $($_.Exception.Message)"
            }
        }
    }

    $fileProfile = if ($null -ne $fileObj -and $null -ne $fileObj.PSObject.Properties['ProfileId']) { [string]$fileObj.ProfileId } else { '' }
    $fileDevice  = if ($null -ne $fileObj -and $null -ne $fileObj.PSObject.Properties['DeviceName']) { [string]$fileObj.DeviceName } else { '' }
    $fileProtKey = if ($null -ne $fileObj -and $null -ne $fileObj.PSObject.Properties['ApiKeyProtected']) { [string]$fileObj.ApiKeyProtected } else { '' }

    $profileId = if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_NEXTDNS_PROFILE_ID)) {
        $env:KAANUTIL_NEXTDNS_PROFILE_ID.Trim()
    } else {
        $fileProfile.Trim()
    }

    $deviceName = if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_NEXTDNS_DEVICE_NAME)) {
        $env:KAANUTIL_NEXTDNS_DEVICE_NAME.Trim()
    } else {
        $fileDevice.Trim()
    }

    $source = 'None'
    $decryptedKey = $null
    if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_NEXTDNS_API_KEY)) {
        $decryptedKey = $env:KAANUTIL_NEXTDNS_API_KEY.Trim()
        $source = 'Env'
    } elseif (-not [string]::IsNullOrWhiteSpace($fileProtKey)) {
        try {
            $entropy = [Text.Encoding]::UTF8.GetBytes('KaanUtil-NextDNS-v1')
            $cipherBytes = [Convert]::FromBase64String($fileProtKey)
            $plainBytes = [System.Security.Cryptography.ProtectedData]::Unprotect(
                $cipherBytes,
                $entropy,
                [System.Security.Cryptography.DataProtectionScope]::CurrentUser
            )
            $decryptedKey = [Text.Encoding]::UTF8.GetString($plainBytes)
            $source = 'File'
        } catch {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "DPAPI ile korunan NextDNS API anahtari cozulemedi: $($_.Exception.Message)"
            }
            $decryptedKey = $null
        }
    } elseif (-not [string]::IsNullOrWhiteSpace($profileId) -or -not [string]::IsNullOrWhiteSpace($deviceName)) {
        $source = if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_NEXTDNS_PROFILE_ID)) { 'Env' } else { 'File' }
    }

    $hasApiKey = -not [string]::IsNullOrWhiteSpace($decryptedKey)

    return [pscustomobject]@{
        ConfigPath = $path
        ProfileId  = $profileId
        DeviceName = $deviceName
        HasApiKey  = $hasApiKey
        Source     = $source
        ApiKey     = $(if ($IncludeSecret -and $hasApiKey) { $decryptedKey } else { $null })
    }
}

function Set-KaanNextDnsConfig {
    <#
    .SYNOPSIS
        NextDNS Profil ID, Cihaz Adı ve DPAPI ile sifrelenmis API anahtarini yerel yapilandirmaya kaydeder.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [AllowEmptyString()][string]$ProfileId,
        [AllowEmptyString()][string]$DeviceName,
        [AllowEmptyString()][string]$ApiKey,
        [switch]$ClearApiKey,
        [string]$ConfigPath,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)

    $trimmedProfile = if ($null -ne $ProfileId) { $ProfileId.Trim() } else { '' }
    if (-not [string]::IsNullOrWhiteSpace($trimmedProfile) -and $trimmedProfile -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS Profil ID: '$trimmedProfile'."
        }
        return $false
    }

    $trimmedDevice = if ($null -ne $DeviceName) { ($DeviceName -replace '[\x00-\x1F\x7F]', '').Trim() } else { '' }
    if ($trimmedDevice.Length -gt 64) {
        $trimmedDevice = $trimmedDevice.Substring(0, 64)
    }

    $path = if (-not [string]::IsNullOrWhiteSpace($ConfigPath)) { $ConfigPath } else { Get-KaanNextDnsConfigPath }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS yerel DPAPI yapilandirmasi guncellenecek: $path"
        }
        return $true
    }

    if (-not $PSCmdlet.ShouldProcess($path, "NextDNS yerel DPAPI yapilandirmasini kaydet")) {
        return $false
    }

    $existing = $null
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        try {
            $raw = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $existing = $raw | ConvertFrom-Json -ErrorAction Stop
            }
        } catch {
            $existing = $null
        }
    }

    $finalProfile = if ($PSBoundParameters.ContainsKey('ProfileId')) {
        $trimmedProfile
    } elseif ($null -ne $existing -and $null -ne $existing.PSObject.Properties['ProfileId']) {
        [string]$existing.ProfileId
    } else {
        ''
    }

    $finalDevice = if ($PSBoundParameters.ContainsKey('DeviceName')) {
        $trimmedDevice
    } elseif ($null -ne $existing -and $null -ne $existing.PSObject.Properties['DeviceName']) {
        [string]$existing.DeviceName
    } else {
        ''
    }

    $finalProtectedKey = if ($ClearApiKey) {
        ''
    } elseif (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
        Add-Type -AssemblyName System.Security -ErrorAction SilentlyContinue
        $entropy = [Text.Encoding]::UTF8.GetBytes('KaanUtil-NextDNS-v1')
        $plainBytes = [Text.Encoding]::UTF8.GetBytes($ApiKey.Trim())
        $cipherBytes = [System.Security.Cryptography.ProtectedData]::Protect(
            $plainBytes,
            $entropy,
            [System.Security.Cryptography.DataProtectionScope]::CurrentUser
        )
        [Convert]::ToBase64String($cipherBytes)
    } elseif ($null -ne $existing -and $null -ne $existing.PSObject.Properties['ApiKeyProtected']) {
        [string]$existing.ApiKeyProtected
    } else {
        ''
    }

    try {
        $parentDir = Split-Path -Parent $path
        if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path -LiteralPath $parentDir)) {
            New-Item -Path $parentDir -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }

        $payload = [ordered]@{
            SchemaVersion   = 1
            ProfileId       = $finalProfile
            DeviceName      = $finalDevice
            ApiKeyProtected = $finalProtectedKey
            UpdatedAtUtc    = [DateTime]::UtcNow.ToString('o')
        }
        $json = $payload | ConvertTo-Json -Depth 4
        [IO.File]::WriteAllText($path, $json, [Text.UTF8Encoding]::new($false))

        if ([string]::IsNullOrWhiteSpace($ConfigPath)) {
            if ($PSBoundParameters.ContainsKey('ProfileId')) {
                if (-not [string]::IsNullOrWhiteSpace($finalProfile)) {
                    $env:KAANUTIL_NEXTDNS_PROFILE_ID = $finalProfile
                } else {
                    Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue
                }
            } elseif (-not [string]::IsNullOrWhiteSpace($finalProfile) -and [string]::IsNullOrWhiteSpace($env:KAANUTIL_NEXTDNS_PROFILE_ID)) {
                $env:KAANUTIL_NEXTDNS_PROFILE_ID = $finalProfile
            }

            if ($PSBoundParameters.ContainsKey('DeviceName')) {
                if (-not [string]::IsNullOrWhiteSpace($finalDevice)) {
                    $env:KAANUTIL_NEXTDNS_DEVICE_NAME = $finalDevice
                } else {
                    Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue
                }
            }
        }

        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            $hasKeyText = if (-not [string]::IsNullOrWhiteSpace($finalProtectedKey)) { 'Kayitli (DPAPI)' } else { 'Yok' }
            Write-KaanUiLog -Level "SUCCESS" -Component "NextDNS" -Message "Yerel NextDNS kasasi kaydedildi (ProfileId='$finalProfile', DeviceName='$finalDevice', ApiKey=$hasKeyText)."
        }
        return $true
    } catch {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "ERROR" -Component "NextDNS" -Message "Yerel NextDNS kasasi yazilamadi: $($_.Exception.Message)"
        }
        return $false
    }
}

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

function Invoke-KaanNextDnsApi {
    <#
    .SYNOPSIS
        https://api.nextdns.io uc noktasina X-Api-Key basligi ile guvenli istek gonderir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Endpoint,

        [ValidateSet('GET', 'POST', 'PATCH', 'DELETE')]
        [string]$Method = 'GET',

        [object]$Body,

        [string]$ApiKey,

        [ValidateRange(3, 60)]
        [int]$TimeoutSeconds = 15
    )

    if ($Endpoint -cnotmatch '^/[A-Za-z0-9/_\.\-\?=&%:+]+$' -or $Endpoint -match '\.\.') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS API uc noktasi reddedildi: '$Endpoint'."
        }
        return $null
    }

    $resolvedKey = if (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
        $ApiKey.Trim()
    } else {
        (Get-KaanNextDnsConfig -IncludeSecret).ApiKey
    }

    if ([string]::IsNullOrWhiteSpace($resolvedKey)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS API anahtari tanimli degil; 'NextDNS Profil & API Ayarla' veya KAANUTIL_NEXTDNS_API_KEY kullanin."
        }
        return $null
    }

    try {
        if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
            Set-KaanTlsSecurityProtocol
        } else {
            $tls = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
                $tls = $tls -bor [Net.SecurityProtocolType]::Tls13
            }
            [Net.ServicePointManager]::SecurityProtocol = $tls
        }
    } catch {
        Write-Verbose "TLS yapilandirmasi atlandi: $($_.Exception.Message)"
    }

    $uri = "https://api.nextdns.io$Endpoint"
    $irmParams = @{
        Uri         = $uri
        Method      = $Method
        Headers     = @{
            'X-Api-Key' = $resolvedKey
            'Accept'    = 'application/json'
        }
        TimeoutSec  = $TimeoutSeconds
        ErrorAction = 'Stop'
    }
    if ($null -ne $Body -and $Method -in @('POST', 'PATCH')) {
        $irmParams['ContentType'] = 'application/json'
        $irmParams['Body'] = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 6 -Compress }
    }

    try {
        $response = Invoke-RestMethod @irmParams
        if (($null -eq $response -or ($response -is [string] -and [string]::IsNullOrEmpty($response))) -and $Method -in @('POST', 'PATCH', 'DELETE')) {
            return [pscustomobject]@{ ok = $true; empty = $true }
        }
        return $response
    } catch {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS API istegi basarisiz ($Method $Endpoint): $($_.Exception.Message)"
        }
        return $null
    }
}

function Test-KaanNextDnsConnection {
    <#
    .SYNOPSIS
        test.nextdns.io ve yerel Windows ag/tarayici ayarlarini denetleyerek NextDNS sizintilarini (most-but-not-all) tespit eder.
    #>
    [CmdletBinding()]
    param(
        [string]$ExpectedProfileId,
        [ValidateRange(3, 30)]
        [int]$TimeoutSeconds = 10,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] test.nextdns.io canli baglanti ve tarayici/IPv6 bypass denetimi yapilacak."
        }
        return [pscustomobject]@{
            Mode                   = 'DryRun'
            Status                 = 'dryrun'
            Protocol               = $null
            Profile                = $null
            Server                 = $null
            ClientName             = $null
            Anycast                = $null
            MatchesExpectedProfile = $true
            ForeignIpv4Adapters    = @()
            ForeignIpv6Adapters    = @()
            BrowserDohPolicyCount  = 0
            Warnings               = @()
        }
    }

    if ([string]::IsNullOrWhiteSpace($ExpectedProfileId)) {
        $ExpectedProfileId = (Get-KaanNextDnsConfig).ProfileId
    }

    try {
        if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
            Set-KaanTlsSecurityProtocol
        } else {
            $tls = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            [Net.ServicePointManager]::SecurityProtocol = $tls
        }
    } catch {
        Write-Verbose "TLS ayari atlandi: $($_.Exception.Message)"
    }

    $probe = $null
    $warnings = [System.Collections.Generic.List[string]]::new()
    try {
        $probe = Invoke-RestMethod -Uri 'https://test.nextdns.io/' -Headers @{ Accept = 'application/json' } -TimeoutSec $TimeoutSeconds -ErrorAction Stop
    } catch {
        $warnings.Add("test.nextdns.io erisilemedi: $($_.Exception.Message)")
    }

    $status        = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['status']) { [string]$probe.status } else { 'unreachable' }
    $protocol      = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['protocol']) { [string]$probe.protocol } else { '' }
    $activeProfile = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['profile']) { [string]$probe.profile } else { '' }
    $server        = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['server']) { [string]$probe.server } else { '' }
    $clientName    = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['clientName']) { [string]$probe.clientName } else { '' }
    $anycast       = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['anycast']) { [bool]$probe.anycast } else { $false }

    if ($status -ne 'ok') {
        $warnings.Add("Bu cihaz su anda NextDNS uzerinden cozumleme yapmiyor (durum: $status).")
    } elseif ($protocol -in @('UDP', 'TCP')) {
        $warnings.Add("Sorgular sifresiz $protocol protokolunu kullaniyor; DoH/DoT onerilir.")
    }

    $matchesProfile = $true
    $isHashedFingerprint = ($activeProfile -cmatch '^fp[0-9a-f]{16}$')
    if (-not [string]::IsNullOrWhiteSpace($ExpectedProfileId) -and -not [string]::IsNullOrWhiteSpace($activeProfile) -and -not $isHashedFingerprint) {
        if (-not [string]::Equals($ExpectedProfileId, $activeProfile, [StringComparison]::OrdinalIgnoreCase)) {
            $matchesProfile = $false
            $warnings.Add("Aktif profil ('$activeProfile') beklenen profilden ('$ExpectedProfileId') farkli.")
        }
    }

    # Yerel IPv4 / IPv6 sizinti denetimi
    $foreignV4 = [System.Collections.Generic.List[string]]::new()
    $foreignV6 = [System.Collections.Generic.List[string]]::new()
    if (Get-Command -Name 'Get-NetAdapter' -ErrorAction SilentlyContinue) {
        try {
            $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
            $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
            foreach ($ad in $adapters) {
                $v4 = @(Get-DnsClientServerAddress -InterfaceIndex $ad.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
                foreach ($ip in $v4) {
                    if ($ip -ne '127.0.0.1' -and $ip -notmatch '^45\.90\.(28|30)\.\d+$') {
                        $foreignV4.Add("$($ad.Name):$ip")
                    }
                }
                $v6 = @(Get-DnsClientServerAddress -InterfaceIndex $ad.InterfaceIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
                foreach ($ip6 in $v6) {
                    if ($ip6 -notmatch '^2a07:a8c[01]::' -and $ip6 -ne '::1' -and $ip6 -notmatch '^fec0:') {
                        $foreignV6.Add("$($ad.Name):$ip6")
                    }
                }
            }
        } catch {
            Write-Verbose "Bagdastirici DNS denetimi atlandi: $($_.Exception.Message)"
        }
    }
    if ($foreignV4.Count -gt 0) {
        $warnings.Add("NextDNS disi IPv4 DNS sunuculari bulundu: $($foreignV4 -join ', ')")
    }
    if ($foreignV6.Count -gt 0) {
        $warnings.Add("IPv6 DNS sizintisi riski (NextDNS disi IPv6 DNS): $($foreignV6 -join ', ')")
    }

    # Tarayici DoH politika denetimi (yerlesik tarayici DoH'u NextDNS'i atlayabilir)
    $browserPolicyCount = 0
    foreach ($bp in @(
        'HKLM:\SOFTWARE\Policies\Google\Chrome',
        'HKLM:\SOFTWARE\Policies\Microsoft\Edge',
        'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'
    )) {
        $pObj = Get-ItemProperty -LiteralPath $bp -ErrorAction SilentlyContinue
        if ($null -ne $pObj -and $null -ne $pObj.PSObject.Properties['DnsOverHttpsMode']) {
            $browserPolicyCount++
        }
    }
    $ffObj = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' -ErrorAction SilentlyContinue
    if ($null -ne $ffObj -and $null -ne $ffObj.PSObject.Properties['Enabled']) {
        $browserPolicyCount++
    }
    if ($browserPolicyCount -eq 0) {
        $warnings.Add("Tarayici DoH ilkeleri tanimli degil; Chrome/Edge/Brave/Firefox yerlesik DoH ile NextDNS'i atlayabilir.")
    }

    return [pscustomobject]@{
        Status                 = $status
        Protocol               = $protocol
        Profile                = $activeProfile
        Server                 = $server
        ClientName             = $clientName
        Anycast                = $anycast
        MatchesExpectedProfile = $matchesProfile
        ForeignIpv4Adapters    = $foreignV4.ToArray()
        ForeignIpv6Adapters    = $foreignV6.ToArray()
        BrowserDohPolicyCount  = $browserPolicyCount
        Warnings               = $warnings.ToArray()
    }
}

function Get-KaanNextDnsProfileSummary {
    <#
    .SYNOPSIS
        NextDNS API uzerinden profil ayarlari ve son sorgu/engelleme/protokol istatistiklerini getirir.
    #>
    [CmdletBinding()]
    param(
        [string]$ProfileId,
        [string]$ApiKey,
        [string]$From = '-24h',
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)

    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        $ProfileId = (Get-KaanNextDnsConfig).ProfileId
    }
    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS Profil ID tanimli degil; once profil ayarlayin."
        }
        return $null
    }
    if ($ProfileId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS Profil ID reddedildi: '$ProfileId'."
        }
        return $null
    }
    if ($From -cnotmatch '^[A-Za-z0-9\-+:._]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS zaman araligi parametresi reddedildi: '$From'."
        }
        return $null
    }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS API analitikleri sorgulanacak (ProfileId=$ProfileId, From=$From)."
        }
        return [pscustomobject]@{ Mode = 'DryRun'; ProfileId = $ProfileId }
    }

    $profRes   = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId" -ApiKey $ApiKey
    if ($null -eq $profRes) { return $null }

    $profData  = if ($null -ne $profRes.PSObject.Properties['data']) { $profRes.data } else { $profRes }
    $statusRes = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/analytics/status?from=$From" -ApiKey $ApiKey
    $protoRes  = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/analytics/protocols?from=$From" -ApiKey $ApiKey
    $devRes    = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/analytics/devices?from=$From" -ApiKey $ApiKey

    $totalQueries = 0L
    $blockedQueries = 0L
    if ($null -ne $statusRes -and $null -ne $statusRes.PSObject.Properties['data']) {
        foreach ($row in @($statusRes.data)) {
            if ($null -eq $row) { continue }
            $q = if ($null -ne $row.PSObject.Properties['queries'] -and $null -ne $row.queries) { [int64]$row.queries } else { 0L }
            $rowStatus = if ($null -ne $row.PSObject.Properties['status']) { [string]$row.status } else { '' }
            $totalQueries += $q
            if ($rowStatus -eq 'blocked') { $blockedQueries += $q }
        }
    }
    $blockedPct = if ($totalQueries -gt 0) { [Math]::Round(($blockedQueries * 100.0) / $totalQueries, 1) } else { 0.0 }

    $encryptedQueries = 0L
    $unencryptedQueries = 0L
    $topProtocols = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $protoRes -and $null -ne $protoRes.PSObject.Properties['data']) {
        foreach ($row in @($protoRes.data)) {
            if ($null -eq $row) { continue }
            $pName = if ($null -ne $row.PSObject.Properties['protocol']) { [string]$row.protocol } else { '' }
            $q = if ($null -ne $row.PSObject.Properties['queries'] -and $null -ne $row.queries) { [int64]$row.queries } else { 0L }
            $topProtocols.Add("${pName}:$q")
            if ($pName -in @('DoH', 'DoT', 'DoQ', 'DNS-over-HTTPS', 'DNS-over-TLS', 'DNS-over-QUIC')) {
                $encryptedQueries += $q
            } else {
                $unencryptedQueries += $q
            }
        }
    }
    $protoTotal = $encryptedQueries + $unencryptedQueries
    $encryptedPct = if ($protoTotal -gt 0) { [Math]::Round(($encryptedQueries * 100.0) / $protoTotal, 1) } else { 0.0 }

    $unidentifiedQueries = 0L
    $deviceCount = 0
    if ($null -ne $devRes -and $null -ne $devRes.PSObject.Properties['data']) {
        $devRows = @($devRes.data)
        $deviceCount = $devRows.Count
        foreach ($row in $devRows) {
            if ($null -eq $row) { continue }
            $devId = if ($null -ne $row.PSObject.Properties['id']) { [string]$row.id } else { '' }
            $devName = if ($null -ne $row.PSObject.Properties['name']) { [string]$row.name } else { '' }
            $devQueries = if ($null -ne $row.PSObject.Properties['queries'] -and $null -ne $row.queries) { [int64]$row.queries } else { 0L }
            if ($devId -eq '__UNIDENTIFIED__' -or [string]::IsNullOrWhiteSpace($devName)) {
                $unidentifiedQueries += $devQueries
            }
        }
    }

    $linkedDdns = ''
    if ($null -ne $profData -and $null -ne $profData.PSObject.Properties['setup'] -and $null -ne $profData.setup -and
        $null -ne $profData.setup.PSObject.Properties['linkedIp'] -and $null -ne $profData.setup.linkedIp -and
        $null -ne $profData.setup.linkedIp.PSObject.Properties['ddns']) {
        $linkedDdns = [string]$profData.setup.linkedIp.ddns
    }
    $profName = if ($null -ne $profData -and $null -ne $profData.PSObject.Properties['name']) { [string]$profData.name } else { '' }

    return [pscustomobject]@{
        ProfileId           = $ProfileId
        ProfileName         = $profName
        LinkedIpDdns        = $linkedDdns
        TotalQueries        = $totalQueries
        BlockedQueries      = $blockedQueries
        BlockedPercent      = $blockedPct
        EncryptedQueries    = $encryptedQueries
        UnencryptedQueries  = $unencryptedQueries
        EncryptedPercent    = $encryptedPct
        UnidentifiedQueries = $unidentifiedQueries
        TopProtocols        = ($topProtocols -join ', ')
        DeviceCount         = $deviceCount
    }
}

function Set-KaanNextDnsListEntry {
    <#
    .SYNOPSIS
        NextDNS Allowlist veya Denylist uzerine alan adi ekler ya da kaldirir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Allowlist', 'Denylist')]
        [string]$List,

        [Parameter(Mandatory = $true)]
        [string]$Domain,

        [string]$ProfileId,
        [string]$ApiKey,
        [bool]$Active = $true,
        [switch]$Remove,
        [switch]$DryRun
    )

    $cleanDomain = $Domain.Trim().ToLowerInvariant()
    if ($cleanDomain -cnotmatch '^[a-z0-9]([a-z0-9\-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9\-]*[a-z0-9])?)+$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz alan adi: '$Domain'."
        }
        return $false
    }

    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        $ProfileId = (Get-KaanNextDnsConfig).ProfileId
    }
    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS Profil ID tanimli degil."
        }
        return $false
    }
    if ($ProfileId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS Profil ID reddedildi: '$ProfileId'."
        }
        return $false
    }

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    $listPath = $List.ToLowerInvariant()

    if ($isDryRun) {
        $op = if ($Remove) { 'silinecek' } else { "eklenecek (active=$Active)" }
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS $listPath -> $cleanDomain $op (ProfileId=$ProfileId)."
        }
        return $true
    }

    if (-not $PSCmdlet.ShouldProcess("$ProfileId/$listPath/$cleanDomain", $(if ($Remove) { "NextDNS listesinden kaldir" } else { "NextDNS listesine ekle" }))) {
        return $false
    }

    $res = if ($Remove) {
        Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/$listPath/$cleanDomain" -Method 'DELETE' -ApiKey $ApiKey
    } else {
        Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/$listPath" -Method 'POST' -Body @{ id = $cleanDomain; active = $Active } -ApiKey $ApiKey
    }
    return ($null -ne $res)
}

function Get-KaanNextDnsEndpoints {
    <#
    .SYNOPSIS
        NextDNS profil kimligi ve cihaz adina gore resmi DoH, DoT/DoQ, IPv4 DoH ve IPv6 uc noktalarini hesaplar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [string]$ProfileId,
        [string]$DeviceName,
        [string]$ConfigPath
    )

    if ([string]::IsNullOrWhiteSpace($ProfileId) -or (-not $PSBoundParameters.ContainsKey('DeviceName') -and [string]::IsNullOrWhiteSpace($DeviceName))) {
        $cfg = Get-KaanNextDnsConfig -ConfigPath $ConfigPath
        if ([string]::IsNullOrWhiteSpace($ProfileId) -and $null -ne $cfg) {
            $ProfileId = [string]$cfg.ProfileId
        }
        if (-not $PSBoundParameters.ContainsKey('DeviceName') -and [string]::IsNullOrWhiteSpace($DeviceName) -and $null -ne $cfg) {
            $DeviceName = [string]$cfg.DeviceName
        }
    }

    $cleanProfile = if ($null -ne $ProfileId) { $ProfileId.Trim() } else { '' }
    if ([string]::IsNullOrWhiteSpace($cleanProfile) -or $cleanProfile -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS uc noktalari hesaplanamadi: gecerli Profil ID bulunamadi."
        }
        return $null
    }

    $cleanDev = if (-not [string]::IsNullOrWhiteSpace($DeviceName)) { ($DeviceName -replace '[\x00-\x1F\x7F]', '').Trim() } else { '' }
    $dohUrl = if (-not [string]::IsNullOrWhiteSpace($cleanDev)) {
        "https://dns.nextdns.io/$cleanProfile/$([Uri]::EscapeDataString($cleanDev))"
    } else {
        "https://dns.nextdns.io/$cleanProfile"
    }

    # Resmi NextDNS DoT/DoQ cihaz adlandirma kurali: bosluklar '--', yalniz [A-Za-z0-9-] korunur.
    $dotLabel = if (-not [string]::IsNullOrWhiteSpace($cleanDev)) {
        ((($cleanDev -replace '\s+', '--') -creplace '[^A-Za-z0-9-]', '').Trim('-'))
    } else { '' }
    $dotHost = if (-not [string]::IsNullOrWhiteSpace($dotLabel)) {
        "$dotLabel-$cleanProfile.dns.nextdns.io"
    } else {
        "$cleanProfile.dns.nextdns.io"
    }

    $ipv6Servers = @()
    if ($cleanProfile -cmatch '^[0-9a-fA-F]{1,32}$') {
        $hextets = @()
        $remaining = $cleanProfile.ToLowerInvariant()
        while ($remaining.Length -gt 4) {
            $hextets = @($remaining.Substring($remaining.Length - 4)) + $hextets
            $remaining = $remaining.Substring(0, $remaining.Length - 4)
        }
        if ($remaining.Length -gt 0) { $hextets = @($remaining) + $hextets }
        $joined = $hextets -join ':'
        $ipv6Servers = @("2a07:a8c0::$joined", "2a07:a8c1::$joined")
    }

    return [pscustomobject]@{
        ProfileId   = $cleanProfile
        DeviceName  = $cleanDev
        DoHUrl      = $dohUrl
        DoTHostname = $dotHost
        Ipv4DoH     = @('45.90.28.0', '45.90.30.0')
        Ipv6Servers = $ipv6Servers
    }
}

function Get-KaanNextDnsProfiles {
    <#
    .SYNOPSIS
        NextDNS API uzerinden hesap profillerini listeler (salt okunur).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [string]$ApiKey,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS API /profiles listesi sorgulanacak."
        }
        return @()
    }

    $res = Invoke-KaanNextDnsApi -Endpoint '/profiles' -Method 'GET' -ApiKey $ApiKey
    if ($null -ne $res -and $null -ne $res.PSObject.Properties['data'] -and $null -ne $res.data) {
        return @($res.data)
    }
    return @()
}

function Set-KaanNextDnsCliConfig {
    <#
    .SYNOPSIS
        Kurulu NextDNS CLI (nextdns.exe) aracini resmi bayraklarla yapilandirir, durumunu denetler veya kaldirir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [string]$ProfileId,
        [ValidatePattern('(?-i)^[0-9]{1,4}(?:KB|MB|GB|B)$')][string]$CacheSize = '10MB',
        [ValidatePattern('(?-i)^[0-9]{1,5}[smh]$')][string]$MaxTtl = '5s',
        [switch]$NoReportClientInfo,
        [switch]$DisableCache,
        [switch]$Uninstall,
        [switch]$StatusOnly,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)

    $findNextDnsCli = {
        $foundCmd = Get-Command -Name 'nextdns' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $foundCmd -and -not [string]::IsNullOrWhiteSpace($foundCmd.Source)) {
            return $foundCmd.Source
        }
        $candidates = @(
            (Join-Path $env:ProgramFiles 'NextDNS\nextdns.exe'),
            (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\nextdns.exe')
        )
        if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
            $candidates += (Join-Path $env:ProgramData 'chocolatey\bin\nextdns.exe')
        }
        foreach ($candidate in $candidates) {
            if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                return $candidate
            }
        }
        return $null
    }
    $cliPath = & $findNextDnsCli

    if ($StatusOnly) {
        if ($isDryRun) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] nextdns.exe status calistirilacak."
            }
            return $true
        }
        if ([string]::IsNullOrWhiteSpace($cliPath)) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS CLI (nextdns.exe) kurulu degil. Uygulamalar sekmesinden 'NextDNS CLI' kurabilirsiniz."
            }
            return $false
        }
        $statusOut = & $cliPath status 2>&1
        $statusExit = $LASTEXITCODE
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message ("NextDNS CLI durum: " + (($statusOut | Out-String).Trim()))
        }
        return ($statusExit -eq 0)
    }

    if ($Uninstall) {
        if ($isDryRun) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] nextdns.exe deactivate && nextdns.exe uninstall calistirilacak."
            }
            return $true
        }
        if (-not $PSCmdlet.ShouldProcess('NextDNS CLI', 'Devre disi birak ve kaldir')) {
            return $false
        }
        if ([string]::IsNullOrWhiteSpace($cliPath)) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS CLI (nextdns.exe) bulunamadi."
            }
            return $false
        }
        $null = & $cliPath deactivate 2>&1
        $null = & $cliPath uninstall 2>&1
        $uExit = $LASTEXITCODE
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level $(if ($uExit -eq 0) { 'SUCCESS' } else { 'WARN' }) -Component "NextDNS" -Message "NextDNS CLI kaldirma tamamlandi (cikis kodu: $uExit)."
        }
        return ($uExit -eq 0)
    }

    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        $ProfileId = (Get-KaanNextDnsConfig).ProfileId
    }
    $isUnattended = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['Unattended'] -eq $true)
    $hasGuiForm = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $null -ne $syncRef['Form'])
    if ([string]::IsNullOrWhiteSpace($ProfileId) -and -not $isDryRun -and -not $isUnattended -and ($hasGuiForm -or ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected))) {
        if (Get-Command -Name 'Show-KaanNextDnsConfigDialog' -ErrorAction SilentlyContinue) {
            $null = Show-KaanNextDnsConfigDialog -DryRun:$isDryRun
            $ProfileId = (Get-KaanNextDnsConfig).ProfileId
        }
    }
    $cleanProfile = if ($null -ne $ProfileId) { $ProfileId.Trim() } else { '' }
    if ([string]::IsNullOrWhiteSpace($cleanProfile) -or $cleanProfile -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz veya eksik NextDNS Profil ID: '$ProfileId'."
        }
        return $false
    }

    $cliArgs = New-Object System.Collections.Generic.List[string]
    $cliArgs.Add('install')
    $cliArgs.Add('-config')
    $cliArgs.Add($cleanProfile)
    $cliArgs.Add('-auto-activate')
    if (-not $NoReportClientInfo) {
        $cliArgs.Add('-report-client-info')
    }
    if (-not $DisableCache) {
        $cliArgs.Add('-cache-size')
        $cliArgs.Add($CacheSize)
        $cliArgs.Add('-max-ttl')
        $cliArgs.Add($MaxTtl)
    }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message ("[DryRun] nextdns.exe " + ($cliArgs -join ' '))
        }
        return $true
    }

    if (-not $PSCmdlet.ShouldProcess("NextDNS CLI ($cleanProfile)", "NextDNS CLI servisini yapilandir ve etkinlestir")) {
        return $false
    }

    $isOffline = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['Offline'] -eq $true)
    if ([string]::IsNullOrWhiteSpace($cliPath) -and -not $isOffline) {
        $wingetCmd = Get-Command -Name 'winget' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $wingetCmd) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "NextDNS CLI bulunamadi; WinGet ile otomatik kuruluyor (NextDNS.NextDNS.CLI)..."
            }
            try {
                $null = & $wingetCmd.Source install --id NextDNS.NextDNS.CLI -e --silent --accept-source-agreements --accept-package-agreements 2>&1
                $cliPath = & $findNextDnsCli
            } catch {
                if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                    Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "WinGet ile NextDNS CLI kurulumu basarisiz: $($_.Exception.Message)"
                }
            }
        }
    }

    if ([string]::IsNullOrWhiteSpace($cliPath)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS CLI (nextdns.exe) bulunamadi. Lutfen Uygulamalar sekmesinden 'NextDNS CLI' (NextDNS.NextDNS.CLI) kurun."
        }
        return $false
    }

    $null = & $cliPath @($cliArgs.ToArray()) 2>&1
    $cliExit = $LASTEXITCODE
    if ($cliExit -eq 0) {
        $statusText = (& $cliPath status 2>&1 | Out-String).Trim()
        if ($statusText -notmatch '(?i)running') {
            $null = & $cliPath activate 2>&1
        }
    }
    if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
        if ($cliExit -eq 0) {
            Write-KaanUiLog -Level "SUCCESS" -Component "NextDNS" -Message "NextDNS CLI '$cleanProfile' profili ile yapilandirildi ve etkinlestirildi."
        } else {
            Write-KaanUiLog -Level "ERROR" -Component "NextDNS" -Message "NextDNS CLI yapilandirilamadi (cikis kodu: $cliExit)."
        }
    }
    return ($cliExit -eq 0)
}
