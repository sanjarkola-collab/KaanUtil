function Set-KaanTcpGlobalTuning {
    <#
    .SYNOPSIS
        Kuresel TCP ve Offload ayarlarini (RSS, AutoTuning, ECN, RSC) yerel PowerShell API'leriyle
        geri alinabilir sekilde uygular (dil bagimsiz; sifir netsh regex kazima, sifir plasebo).
    .DESCRIPTION
        Yalniz kanitli ag gecikmesi ve stabilite ayarlarina dokunur:
          - ReceiveSideScaling       = Enabled   (Get/Set-NetOffloadGlobalSetting)
          - ReceiveSegmentCoalescing = Disabled  (Get/Set-NetOffloadGlobalSetting)
          - AutoTuningLevelLocal     = Normal    (Get/Set-NetTCPSetting -SettingName Internet)
          - EcnCapability            = Disabled  (Get/Set-NetTCPSetting -SettingName Internet)
        BBR2, NetworkThrottlingIndex=0xFFFFFFFF veya global Nagle degisikligi ASLA yapilmaz.
    .PARAMETER Undo
        Kayitli onceki degerleri geri yukler.
    .OUTPUTS
        [bool] Tum adimlar basariliysa $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\tcp-global.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $settings = @(
        [pscustomobject]@{ Key = 'rss';             Label = 'ReceiveSideScaling';       Target = 'enabled';  Group = 'Offload' },
        [pscustomobject]@{ Key = 'autotuninglevel'; Label = 'AutoTuningLevelLocal';     Target = 'normal';   Group = 'Tcp' },
        [pscustomobject]@{ Key = 'rsc';             Label = 'ReceiveSegmentCoalescing'; Target = 'disabled'; Group = 'Offload' },
        [pscustomobject]@{ Key = 'ecncapability';   Label = 'EcnCapability';            Target = 'disabled'; Group = 'Tcp' }
    )

    $applyNativeSetting = {
        param([string]$Key, [string]$Value)
        try {
            switch ($Key) {
                'rss' {
                    if (-not (Get-Command -Name 'Set-NetOffloadGlobalSetting' -ErrorAction SilentlyContinue)) { return $false }
                    $val = if ($Value -ieq 'enabled') { 'Enabled' } else { 'Disabled' }
                    Set-NetOffloadGlobalSetting -ReceiveSideScaling $val -Confirm:$false -ErrorAction Stop | Out-Null
                    return $true
                }
                'rsc' {
                    if (-not (Get-Command -Name 'Set-NetOffloadGlobalSetting' -ErrorAction SilentlyContinue)) { return $false }
                    $val = if ($Value -ieq 'enabled') { 'Enabled' } else { 'Disabled' }
                    Set-NetOffloadGlobalSetting -ReceiveSegmentCoalescing $val -Confirm:$false -ErrorAction Stop | Out-Null
                    return $true
                }
                'autotuninglevel' {
                    if (-not (Get-Command -Name 'Set-NetTCPSetting' -ErrorAction SilentlyContinue)) { return $false }
                    $levelMap = @{
                        'normal'            = 'Normal'
                        'disabled'          = 'Disabled'
                        'highlyrestricted'  = 'HighlyRestricted'
                        'restricted'        = 'Restricted'
                        'experimental'      = 'Experimental'
                    }
                    $val = if ($levelMap.ContainsKey($Value.ToLowerInvariant())) { $levelMap[$Value.ToLowerInvariant()] } else { $Value }
                    Set-NetTCPSetting -SettingName 'Internet' -AutoTuningLevelLocal $val -Confirm:$false -ErrorAction Stop | Out-Null
                    return $true
                }
                'ecncapability' {
                    if (-not (Get-Command -Name 'Set-NetTCPSetting' -ErrorAction SilentlyContinue)) { return $false }
                    $val = if ($Value -ieq 'enabled') { 'Enabled' } else { 'Disabled' }
                    Set-NetTCPSetting -SettingName 'Internet' -EcnCapability $val -Confirm:$false -ErrorAction Stop | Out-Null
                    return $true
                }
                default { return $false }
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Yerel TCP/Offload ayari uygulanamadi ($Key=$Value): $($_.Exception.Message)"
            return $false
        }
    }

    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "TCP kuresel ayar geri alma kaydi yok; degisiklik yapilmadi."
            return $false
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { return $false }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "TCP geri alma kaydi okunamadi: $($_.Exception.Message)"
            return $false
        }

        $ok = $true
        foreach ($s in $settings) {
            $prop = $saved.PSObject.Properties[$s.Key]
            if ($null -eq $prop -or [string]::IsNullOrWhiteSpace([string]$prop.Value)) { continue }
            $previous = [string]$prop.Value
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message ("[DryRun] {0} -> {1} (geri alma)" -f $s.Label, $previous)
            } else {
                if (-not (& $applyNativeSetting $s.Key $previous)) { $ok = $false }
            }
        }

        if ($ok -and -not $isDryRun) {
            Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Kuresel TCP/Offload ayarlari geri yuklendi."
        }
        return $ok
    }

    # ---------------- Uygulama ----------------
    $current = Get-KaanTcpGlobalState -Settings $settings
    if ($null -eq $current) { return $false }

    $toApply = @()
    foreach ($s in $settings) {
        if (-not $current.ContainsKey($s.Key)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "'$($s.Key)' mevcut degeri okunamadi ($($s.Label)); geri alinamayacagi icin ATLANDI."
            continue
        }
        if ($current[$s.Key] -eq $s.Target) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "'$($s.Key)' zaten '$($s.Target)'; degistirilmedi."
            continue
        }
        $toApply += $s
    }

    if ($toApply.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Kuresel TCP/Offload ayarlari zaten hedef degerlerde; degisiklik gerekmedi."
        return $true
    }

    if ($isDryRun) {
        foreach ($s in $toApply) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message ("[DryRun] {0}={1} (mevcut: {2})" -f $s.Label, $s.Target, $current[$s.Key])
        }
        return $true
    }

    $snapshot = [ordered]@{}
    try {
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "Network")) { throw "Geri alma klasoru guvenli sekilde hazirlanamadi." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { throw "Mevcut geri alma kaydinin sahibi guvenilir degil." }
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            $existing = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            foreach ($property in $existing.PSObject.Properties) { $snapshot[$property.Name] = $property.Value }
        }
        foreach ($s in $toApply) {
            if (-not $snapshot.Contains($s.Key)) { $snapshot[$s.Key] = $current[$s.Key] }
        }
        ([pscustomobject]$snapshot | ConvertTo-Json -Depth 5) |
            Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "TCP geri alma kaydi yazilamadi; hicbir ayar degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    $ok = $true
    foreach ($s in $toApply) {
        if (-not (& $applyNativeSetting $s.Key $s.Target)) { $ok = $false }
    }

    $after = Get-KaanTcpGlobalState -Settings $settings
    if ($null -ne $after) {
        foreach ($s in $toApply) {
            if ($after.ContainsKey($s.Key) -and $after[$s.Key] -ne $s.Target) {
                Write-KaanUiLog -Level "WARN" -Component "Network" -Message "'$($s.Key)' istenen degere gecmedi (hala '$($after[$s.Key])')."
                $ok = $false
            }
        }
    }

    if ($ok) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message ("Kuresel TCP/Offload ayarlari uygulandi: {0}" -f (($toApply | ForEach-Object { "$($_.Key)=$($_.Target)" }) -join ', '))
    }
    return $ok
}
