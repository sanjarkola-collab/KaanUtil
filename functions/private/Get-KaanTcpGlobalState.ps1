function Get-KaanTcpGlobalState {
    <#
    .SYNOPSIS
        Turkce/Ingilizce Windows dilinden bagimsiz olarak yerel PowerShell TCP/Offload API'leriyle
        mevcut kuresel TCP ve Offload degerlerini okur (sifir netsh metin kazima).
    .DESCRIPTION
        Okunan kaynaklar:
          - Get-NetTCPSetting -SettingName Internet -> AutoTuningLevelLocal, EcnCapability
          - Get-NetOffloadGlobalSetting             -> ReceiveSideScaling, ReceiveSegmentCoalescing
        Okunamayan ayar sonuc tablosuna eklenmez; boylece Set-KaanTcpGlobalTuning geri alinamayacak
        bir degisiklik yapmaz.
    .PARAMETER Settings
        Key ozelligi iceren ayar nesneleri dizisi.
    .OUTPUTS
        [hashtable] Key -> kucuk harfli deger. Okuma tamamen basarisizsa $null.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]$Settings
    )

    $hasTcpCmd = $null -ne (Get-Command -Name 'Get-NetTCPSetting' -ErrorAction SilentlyContinue)
    $hasOffloadCmd = $null -ne (Get-Command -Name 'Get-NetOffloadGlobalSetting' -ErrorAction SilentlyContinue)
    if (-not $hasTcpCmd -and -not $hasOffloadCmd) {
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Get-NetTCPSetting ve Get-NetOffloadGlobalSetting modulleri bulunamadi."
        return $null
    }

    $tcpObj = $null
    $offloadObj = $null
    if ($hasTcpCmd) {
        try {
            $tcpObj = Get-NetTCPSetting -SettingName 'Internet' -ErrorAction Stop | Select-Object -First 1
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Network" -Message "Get-NetTCPSetting okunamadi: $($_.Exception.Message)"
        }
    }
    if ($hasOffloadCmd) {
        try {
            $offloadObj = Get-NetOffloadGlobalSetting -ErrorAction Stop | Select-Object -First 1
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Network" -Message "Get-NetOffloadGlobalSetting okunamadi: $($_.Exception.Message)"
        }
    }

    if ($null -eq $tcpObj -and $null -eq $offloadObj) {
        return $null
    }

    $current = @{}
    foreach ($s in @($Settings)) {
        switch ([string]$s.Key) {
            'rss' {
                if ($null -ne $offloadObj -and $null -ne $offloadObj.PSObject.Properties['ReceiveSideScaling'] -and $null -ne $offloadObj.ReceiveSideScaling) {
                    $current['rss'] = ([string]$offloadObj.ReceiveSideScaling).ToLowerInvariant()
                }
            }
            'rsc' {
                if ($null -ne $offloadObj -and $null -ne $offloadObj.PSObject.Properties['ReceiveSegmentCoalescing'] -and $null -ne $offloadObj.ReceiveSegmentCoalescing) {
                    $current['rsc'] = ([string]$offloadObj.ReceiveSegmentCoalescing).ToLowerInvariant()
                }
            }
            'autotuninglevel' {
                if ($null -ne $tcpObj -and $null -ne $tcpObj.PSObject.Properties['AutoTuningLevelLocal'] -and $null -ne $tcpObj.AutoTuningLevelLocal) {
                    $current['autotuninglevel'] = ([string]$tcpObj.AutoTuningLevelLocal).ToLowerInvariant()
                }
            }
            'ecncapability' {
                if ($null -ne $tcpObj -and $null -ne $tcpObj.PSObject.Properties['EcnCapability'] -and $null -ne $tcpObj.EcnCapability) {
                    $current['ecncapability'] = ([string]$tcpObj.EcnCapability).ToLowerInvariant()
                }
            }
        }
    }
    return $current
}
