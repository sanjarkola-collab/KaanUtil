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
