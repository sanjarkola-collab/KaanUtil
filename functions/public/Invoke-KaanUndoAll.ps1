function Invoke-KaanUndoAll {
    <#
    .SYNOPSIS
        Önerilen KaanUtil paketinin kayıtlı ve desteklenen bölümlerini geri alır.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync }
               elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) }
               else { $null }

    $syncDryRun = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['DryRun'] } else { $null }
    $isDryRun = [bool]$DryRun -or ($syncDryRun -eq $true)
    $failures = [Collections.Generic.List[string]]::new()

    function Invoke-KaanUndoStep {
        param(
            [Parameter(Mandatory)][string]$Label,
            [Parameter(Mandatory)][scriptblock]$Operation
        )

        try {
            $stepOutput = @(& $Operation)
            $reportedFailure = @($stepOutput | Where-Object { $_ -is [bool] -and -not $_ }).Count -gt 0
            if ($reportedFailure) {
                $failures.Add($Label)
                Write-KaanUiLog -Level "WARN" -Component "UndoAll" -Message "Geri alma adımı tamamlanamadı: $Label"
                return $false
            }
            return $true
        } catch {
            $failures.Add($Label)
            Write-KaanUiLog -Level "ERROR" -Component "UndoAll" -Message "Geri alma adımı çalıştırılamadı ($Label): $($_.Exception.Message)"
            return $false
        }
    }

    Show-KaanBanner -SubTitle "ÖNERİLEN PAKETİN DESTEKLENEN BÖLÜMLERİNİ GERİ AL"
    Write-Host "  =================================================================================" -ForegroundColor Magenta
    Write-Host "  KAANUTIL TARAFINDAN KAYDEDİLEN AYARLAR ÖNCEKİ DURUMLARINA DÖNDÜRÜLECEK" -ForegroundColor Yellow
    Write-Host "  =================================================================================" -ForegroundColor Magenta
    Write-Host "  Geri alınacak kapsam:" -ForegroundColor Gray
    Write-Host "  1. Paket içindeki Windows tweak kayıtları" -ForegroundColor White
    Write-Host "  2. Paketle uygulanan altı ASR kuralı ve LSA koruması (durum kaydı varsa)" -ForegroundColor White
    Write-Host "  3. GoodbyeDPI servisi" -ForegroundColor White
    Write-Host "  4. DNS, DoH ve tarayıcı ilkeleri (durum kaydı varsa)" -ForegroundColor White
    Write-Host "  5. Canary tuzakları ve dosya sistemi denetimi" -ForegroundColor White
    Write-Host "  6. Zamanlayıcı / BCD ayarları (KaanUtil kaydı varsa)" -ForegroundColor White
    Write-Host "  7. StevenBlack hosts kalkanı" -ForegroundColor White
    Write-Host "  Not: Silinmiş Defender istisnaları yalnız CrysisTweaks 'Seçilenleri Geri Al' ile kayıttan geri eklenir; geçici dosyalar geri getirilemez." -ForegroundColor Yellow
    Write-Host "  ---------------------------------------------------------------------------------" -ForegroundColor DarkGray

    $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } else { $null }
    if ($null -eq $form -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        $confirm = Read-Host "`n  Kayıtlı ve desteklenen ayarları geri almak istiyor musunuz? (E/H)"
        if ($confirm -notmatch "^(E|Y)$") {
            Write-Host "`n  İşlem iptal edildi." -ForegroundColor Yellow
            return $false
        }
    }

    Write-Host "`n  [1/7] Windows tweak kayıtları geri alınıyor..." -ForegroundColor Cyan
    foreach ($tweakId in @("DisableTelemetry", "DisableWin11Ads", "ClassicContextMenu", "ExplorerTweaks", "DisableGameDvr", "DisableNicPowerSaving", "DisableDeliveryOptimization")) {
        [void](Invoke-KaanUndoStep -Label $tweakId -Operation { Undo-KaanTweak -TweakId $tweakId -DryRun:$isDryRun })
    }
    if (Get-Command -Name 'Invoke-KaanTweak' -ErrorAction SilentlyContinue) {
        [void](Invoke-KaanUndoStep -Label "DisableBingSearch" -Operation { Invoke-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$isDryRun })
    } elseif (Get-Command -Name 'Set-KaanRegistry' -ErrorAction SilentlyContinue) {
        [void](Invoke-KaanUndoStep -Label "DisableBingSearch" -Operation {
            Set-KaanRegistry -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" -Name "BingSearchEnabled" -Type "DWord" -Value "1" -Owner "WPFToggleBingSearch" -DryRun:$isDryRun
        })
    }

    # AG GECIKMESI OPTIMIZASYONU DA GERI ALINIR.
    # Optimize-KaanNetworkLatency'nin -Undo dali VARDI ama depoda onu cagiran
    # TEK BIR YER YOKTU (olculdu: bes cagri yerinin hepsi uygulama tarafi).
    # Yani MMCSS, arayuz basina TCP, NIC guc ve RSS ayarlari "hepsini geri al"
    # dendiginde de sistemde KALIYORDU - kullanicinin geri aldigini sandigi
    # ayarlar duruyordu.
    Write-Host "`n  [1b/7] Ağ gecikmesi optimizasyonu geri alınıyor..." -ForegroundColor Cyan
    [void](Invoke-KaanUndoStep -Label "Ağ gecikmesi (MMCSS/TCP/NIC/RSS)" -Operation {
        $hasNetBackup = $false
        if (Get-Command Get-KaanTrustedBackupFile -ErrorAction SilentlyContinue) {
            $hasNetBackup = [bool](Get-KaanTrustedBackupFile -Filter 'NetworkLatency_*' -Component "UndoAll") -or
                            [bool](Get-KaanTrustedBackupFile -Filter 'NetworkRss_*' -Component "UndoAll")
        }
        if (-not $hasNetBackup) {
            Write-KaanUiLog -Level "INFO" -Component "UndoAll" -Message "Ağ gecikmesi optimizasyonu için KaanUtil kaydı yok; atlandı."
            return $true
        }
        Optimize-KaanNetworkLatency -Undo -DryRun:$isDryRun
    })

    Write-Host "`n  [2/7] Paket ASR/LSA durumu geri yükleniyor..." -ForegroundColor Cyan
    $packageAsrKeys = @("BlockLsassCredentialTheft", "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockOfficeChildProcesses", "BlockOfficeMacroWin32Api", "BlockOfficeCodeInjection")
    [void](Invoke-KaanUndoStep -Label "Defender ASR ve LSA" -Operation {
        Undo-KaanEndpointHardening -AsrRuleKeys $packageAsrKeys -DisableLsaProtection -IncludeExclusions -DryRun:$isDryRun
    })

    Write-Host "`n  [3/7] VPN Guard ve GoodbyeDPI servisi kaldırılıyor..." -ForegroundColor Cyan
    [void](Invoke-KaanUndoStep -Label "VPN Guard" -Operation {
        Unregister-KaanVpnGuard -DryRun:$isDryRun
    })
    [void](Invoke-KaanUndoStep -Label "GoodbyeDPI" -Operation {
        Remove-KaanGoodbyeDpi -DryRun:$isDryRun
    })

    Write-Host "`n  [4/7] Kayıtlı DNS/DoH durumu geri yükleniyor..." -ForegroundColor Cyan
    [void](Invoke-KaanUndoStep -Label "DNS ve DoH" -Operation {
        Restore-KaanDnsState -DryRun:$isDryRun
    })

    Write-Host "`n  [5/7] Canary tuzakları kaldırılıyor, denetim ayarı geri yükleniyor..." -ForegroundColor Cyan
    # Deleting only the record folder left the decoys in the application folders and file
    # system auditing on; the decommission removes the decoys and restores the audit setting
    [void](Invoke-KaanUndoStep -Label "Canary dosyaları" -Operation {
        Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun
    })

    Write-Host "`n  [6/7] Zamanlayıcı / BCD ayarları geri yükleniyor..." -ForegroundColor Cyan
    [void](Invoke-KaanUndoStep -Label "Zamanlayıcı/BCD" -Operation {
        # Without a KaanUtil record Restore-KaanTimerResolutionBcd resets the values to Windows
        # defaults; here that would also erase BCD settings the user made by hand
        if (-not (Test-KaanTimerBcdRecord)) {
            Write-KaanUiLog -Level "INFO" -Component "UndoAll" -Message "Zamanlayıcı/BCD için KaanUtil kaydı yok; atlandı."
        } else {
            Restore-KaanTimerResolutionBcd -DryRun:$isDryRun
        }
        if (Get-Command Restore-KaanTimerResolutionNt -ErrorAction SilentlyContinue) {
            Restore-KaanTimerResolutionNt -DryRun:$isDryRun
        }
    })

    Write-Host "`n  [7/7] Hosts kalkanı kaldırılıyor..." -ForegroundColor Cyan
    [void](Invoke-KaanUndoStep -Label "Hosts kalkanı" -Operation {
        Set-KaanHostsShield -Undo -DryRun:$isDryRun
    })

    if ($failures.Count -gt 0) {
        Write-Host "`n  Geri alma kısmen tamamlandı. Eksik adımlar: $($failures -join ', ')" -ForegroundColor Yellow
        Write-KaanUiLog -Level "WARN" -Component "UndoAll" -Message "Geri alma kısmen tamamlandı; eksik adımlar: $($failures -join ', ')"
        return $false
    }

    Write-Host "`n  =================================================================================" -ForegroundColor Green
    Write-Host "  DESTEKLENEN PAKET AYARLARI ÖNCEKİ DURUMLARINA DÖNDÜRÜLDÜ" -ForegroundColor Green
    Write-Host "  =================================================================================" -ForegroundColor Green
    $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } else { $null }
    if ($null -eq $form -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        Read-Host "  Devam etmek için ENTER tuşuna basın..." | Out-Null
    }
    return $true
}
