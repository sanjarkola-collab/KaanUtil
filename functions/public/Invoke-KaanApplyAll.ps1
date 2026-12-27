function Invoke-KaanApplyAll {
    <#
    .SYNOPSIS
        Önerilen KaanUtil güvenlik, gizlilik, DNS ve geri alınabilir NIC ayarlarını uygular.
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

    function Invoke-KaanApplyStep {
        param(
            [Parameter(Mandatory)][string]$Label,
            [Parameter(Mandatory)][scriptblock]$Operation
        )

        try {
            $stepOutput = @(& $Operation)
            $reportedFailure = @($stepOutput | Where-Object { $_ -is [bool] -and -not $_ }).Count -gt 0
            if ($reportedFailure) {
                $failures.Add($Label)
                Write-KaanUiLog -Level "ERROR" -Component "ApplyAll" -Message "Adım başarısız sonuç bildirdi: $Label"
                return $false
            }
            return $true
        } catch {
            $failures.Add($Label)
            Write-KaanUiLog -Level "ERROR" -Component "ApplyAll" -Message "Adım çalıştırılamadı ($Label): $($_.Exception.Message)"
            return $false
        }
    }

    Show-KaanBanner -SubTitle "ÖNERİLEN KAANUTIL PAKETİNİ UYGULA"
    Write-Host "  =================================================================================" -ForegroundColor Cyan
    Write-Host "  ÖNERİLEN SİSTEM VE GÜVENLİK YAPILANDIRMASI BAŞLATILIYOR" -ForegroundColor Yellow
    Write-Host "  =================================================================================" -ForegroundColor Cyan
    Write-Host "  Uygulanacak adımlar:" -ForegroundColor Gray
    Write-Host "  1. Cloudflare DoH (Policy 2, UDP geri dönüş açık)" -ForegroundColor White
    Write-Host "  2. Windows reklam, telemetri, Bing, Widget ve teslim iyileştirme ayarları" -ForegroundColor White
    Write-Host "  3. Klasik sağ tık menüsü ve Gezgin ayarları" -ForegroundColor White
    Write-Host "  4. Defender ASR Tier 1/2 ve LSA koruması" -ForegroundColor White
    Write-Host "  5. Riskli görünen Defender istisnalarının temizlenmesi (kaldırılan yollar kaydedilir; CrysisTweaks 'Seçilenleri Geri Al' ile geri eklenir)" -ForegroundColor Yellow
    Write-Host "  6. Doğrulanmış yerel GoodbyeDPI servisi (varsa)" -ForegroundColor White
    Write-Host "  7. Desteklenen NIC güç tasarrufu ayarları (durum yedekli)" -ForegroundColor White
    Write-Host "  8. Geçici dosyaların temizlenmesi (geri alınamaz)" -ForegroundColor Yellow
    Write-Host "  ---------------------------------------------------------------------------------" -ForegroundColor DarkGray

    $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } else { $null }
    if ($null -eq $form -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        $confirm = Read-Host "`n  Geri alınamayan iki adımı da içeren bu paketi başlatmak istiyor musunuz? (E/H)"
        if ($confirm -notmatch "^(E|Y)$") {
            Write-Host "`n  İşlem iptal edildi." -ForegroundColor Yellow
            return $false
        }
    }

    Write-Host "`n  [1/8] Cloudflare DoH yapılandırılıyor..." -ForegroundColor Cyan
    [void](Invoke-KaanApplyStep -Label "Cloudflare DoH" -Operation {
        Set-KaanNextDnsDoH -Provider "Cloudflare" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun
    })

    Write-Host "`n  [2/8] Gizlilik ve Windows öneri ayarları uygulanıyor..." -ForegroundColor Cyan
    foreach ($tweakId in @("DisableTelemetry", "DisableWin11Ads", "DisableDeliveryOptimization")) {
        [void](Invoke-KaanApplyStep -Label $tweakId -Operation { Invoke-KaanTweak -TweakId $tweakId -DryRun:$isDryRun })
    }
    [void](Invoke-KaanApplyStep -Label "DisableBingSearch" -Operation { Undo-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$isDryRun })

    Write-Host "`n  [3/8] Sağ tık menüsü ve Gezgin ayarlanıyor..." -ForegroundColor Cyan
    foreach ($tweakId in @("ClassicContextMenu", "ExplorerTweaks")) {
        [void](Invoke-KaanApplyStep -Label $tweakId -Operation { Invoke-KaanTweak -TweakId $tweakId -DryRun:$isDryRun })
    }

    Write-Host "`n  [4/8] Defender ASR ve LSA koruması etkinleştiriliyor..." -ForegroundColor Cyan
    $asrKeys = @("BlockLsassCredentialTheft", "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockOfficeChildProcesses", "BlockOfficeMacroWin32Api", "BlockOfficeCodeInjection")
    [void](Invoke-KaanApplyStep -Label "Defender ASR ve LSA" -Operation {
        Invoke-KaanEndpointHardening -AsrRuleKeys $asrKeys -EnableLsaProtection -DryRun:$isDryRun
    })

    Write-Host "`n  [5/8] Riskli görünen Defender istisnaları temizleniyor..." -ForegroundColor Cyan
    [void](Invoke-KaanApplyStep -Label "Defender istisna temizliği" -Operation {
        Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions -DryRun:$isDryRun
    })

    Write-Host "`n  [6/8] GoodbyeDPI yerel kurulumu doğrulanıyor..." -ForegroundColor Cyan
    [void](Invoke-KaanApplyStep -Label "GoodbyeDPI" -Operation {
        # "Balanced" ValidateSet'te YOK; bu cagri ParameterBindingValidationException
        # firlatip "Tumunu Uygula" akisini DPI adiminda kiriyordu. Toplu akislarda
        # kardes fonksiyon Invoke-KaanCrysisDayiBatch ile ayni profil kullanilir.
        Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun
    })

    Write-Host "`n  [7/8] NIC güç yönetimi yapılandırılıyor..." -ForegroundColor Cyan
    [void](Invoke-KaanApplyStep -Label "NIC güç yönetimi" -Operation {
        Set-KaanNetworkAdapterPolicy -Mode "PowerSaving" -DryRun:$isDryRun
    })

    Write-Host "`n  [8/8] Geçici dosyalar temizleniyor..." -ForegroundColor Cyan
    [void](Invoke-KaanApplyStep -Label "Geçici dosya temizliği" -Operation {
        Invoke-KaanTweak -TweakId "CleanTempFiles" -DryRun:$isDryRun
    })

    if ($failures.Count -gt 0) {
        Write-Host "`n  Paket kısmen tamamlandı. Başarısız adımlar: $($failures -join ', ')" -ForegroundColor Yellow
        Write-KaanUiLog -Level "ERROR" -Component "ApplyAll" -Message "Paket kısmen tamamlandı; başarısız adımlar: $($failures -join ', ')"
        return $false
    }

    Write-Host "`n  =================================================================================" -ForegroundColor Green
    Write-Host "  ÖNERİLEN KAANUTIL PAKETİ BAŞARIYLA TAMAMLANDI" -ForegroundColor Green
    Write-Host "  =================================================================================" -ForegroundColor Green
    $form = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Form'] } else { $null }
    if ($null -eq $form -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
        Read-Host "  Devam etmek için ENTER tuşuna basın..." | Out-Null
    }
    return $true
}
