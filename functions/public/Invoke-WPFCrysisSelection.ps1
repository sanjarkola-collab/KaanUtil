function Set-WPFCrysisPresetSelection {
    <#
    .SYNOPSIS
        Yalniz CrysisTweaks kutularini bir preset ile gunceller.
    #>
    [CmdletBinding()]
    param([AllowNull()][string]$Preset)

    $crysisKeys = @($sync.configs.crysistweaks.PSObject.Properties.Name)
    $crysisSet = [Collections.Generic.HashSet[string]]::new([string[]]$crysisKeys, [StringComparer]::OrdinalIgnoreCase)
    $preserved = @($sync.selectedTweaks | Where-Object { -not $crysisSet.Contains([string]$_) })
    $requested = @()

    if (-not [string]::IsNullOrWhiteSpace($Preset)) {
        if (-not $sync.configs.preset.PSObject.Properties[$Preset]) {
            throw "Bilinmeyen Crysis profili: $Preset"
        }
        $presetKeys = @($sync.configs.preset.$Preset)

        # Presetler standart WinUtil ve CrysisTweaks ogelerini birlikte tasir.
        # Once tum profili birlesik katalogda dogrula; boylece eski/yazim hatali bir
        # Crysis ID'si sessizce filtrelenip "profil secildi ama kutu bos" durumuna
        # donusmez. Sonra yalniz bu panelin anahtarlarini izole ederek uygula.
        Update-WinUtilSelections -flatJson $presetKeys -ValidateOnly | Out-Null
        $requested = @($presetKeys | Where-Object { $crysisSet.Contains([string]$_) })
    }

    $next = [Collections.Generic.List[string]]::new()
    foreach ($key in @($preserved + $requested | Select-Object -Unique)) { $next.Add([string]$key) }
    $sync.selectedTweaks = $next
    Reset-WPFCheckBoxes -doToggles $false -checkboxfilterpattern "WPFTweaks*"

    Write-KaanUiLog -Level "INFO" -Component "Crysis" -Message "Crysis secimi guncellendi: $($requested.Count) oge. Diger Tweaks secimleri korundu."
}

function Invoke-WPFCrysisSelectedTweaks {
    <#
    .SYNOPSIS
        Yalniz CrysisTweaks panelinde secili ogeleri arka planda uygular veya geri alir.
    #>
    [CmdletBinding()]
    param([switch]$Undo)

    if ($sync.ProcessRunning -or $sync.Win11ISOProcessRunning) {
        Write-KaanUiLog -Level "WARN" -Component "Crysis" -Message "Devam eden islem bitmeden ikinci bir Crysis plani baslatilamaz."
        return
    }

    $crysisSet = [Collections.Generic.HashSet[string]]::new(
        [string[]]@($sync.configs.crysistweaks.PSObject.Properties.Name),
        [StringComparer]::OrdinalIgnoreCase
    )
    # GOREV 3 - Cakisma korumasi: bu panel yalniz Crysis ogelerini uygular, ancak
    # secimde ayni registry degerlerini hedefleyen bir tweaks.json esi varsa o da
    # plandan cikarilir; aksi halde Tweaks sekmesinden calistirildiginda iki motor
    # ayni degeri farkli degerlere yazar.
    $resolved = @(Resolve-KaanSelectionConflicts -SelectedKeys ([string[]]@($sync.selectedTweaks)))
    $selected = @($resolved | Where-Object { $crysisSet.Contains([string]$_) })
    if ($selected.Count -eq 0) {
        [System.Windows.MessageBox]::Show(
            "Once CrysisTweaks panelinden en az bir oge secin.",
            "KaanUtil",
            [System.Windows.MessageBoxButton]::OK,
            [System.Windows.MessageBoxImage]::Information
        ) | Out-Null
        return
    }

    if (-not $Undo -and -not ($sync.DryRun -eq $true) -and $selected -contains "WPFTweaksClearDefenderExclusions") {
        $choice = [System.Windows.MessageBox]::Show(
            $sync.Form,
            "Seçiminiz riskli görünen Defender istisnalarını silecek. Silinen istisnalar KaanUtil tarafından otomatik geri getirilemez. Devam etmek istiyor musunuz?",
            "KaanUtil - geri alınamaz işlem",
            [System.Windows.MessageBoxButton]::YesNo,
            [System.Windows.MessageBoxImage]::Warning,
            [System.Windows.MessageBoxResult]::No
        )
        if ($choice -ne [System.Windows.MessageBoxResult]::Yes) {
            Write-KaanUiLog -Level "INFO" -Component "Crysis" -Message "Defender istisna temizliği kullanıcı tarafından iptal edildi."
            return
        }
    }

    $sync.ProcessRunning = $true
    $verb = if ($Undo) { "Geri alma" } else { "Uygulama" }
    Set-WinUtilTweaksProgressIndicator -Visible $true -Label "$verb plani baslatiliyor ($($selected.Count) oge)..." -Percent 0

    try {
        Invoke-WPFRunspace -OperationName $(if ($Undo) { "Crysis selected tweaks undo" } else { "Crysis selected tweaks apply" }) -ResetProcessRunning -ParameterList @(("tweaks", $selected), ("undo", [bool]$Undo)) -ScriptBlock {
            param($tweaks, $undo)
            $failed = [Collections.Generic.List[string]]::new()
            try {
                for ($index = 0; $index -lt $tweaks.Count; $index++) {
                    $label = if ($undo) { "Geri aliniyor" } else { "Uygulaniyor" }
                    Set-WinUtilTweaksProgressIndicator -Visible $true -Label "$label`: $($tweaks[$index])" -Percent (($index / [Math]::Max($tweaks.Count, 1)) * 100)
                    $result = @(Invoke-WinUtilTweaks -CheckBox $tweaks[$index] -undo:$undo)
                    $reportedFailure = @($result | Where-Object { $_ -is [bool] -and -not $_ }).Count -gt 0
                    if ($reportedFailure) { $failed.Add([string]$tweaks[$index]) }
                }

                if ($failed.Count -gt 0) {
                    throw "Basarisiz Crysis ogeleri: $($failed -join ', ')"
                }
                Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Crysis islemi tamamlandi" -Percent 100
                Write-KaanUiLog -Level "SUCCESS" -Component "Crysis" -Message "$($tweaks.Count) Crysis ogesi tamamlandi."
                Update-KaanUiDispatch {
                    if ($sync.WPFCrysisStatusText) {
                        $sync.WPFCrysisStatusText.Text = "Secili Crysis islemleri basariyla tamamlandi."
                        $sync.WPFCrysisStatusText.Foreground = "#39FF14"
                    }
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Crysis" -Message $_.Exception.Message
                Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Crysis islemi basarisiz" -Percent 100
                Update-KaanUiDispatch {
                    if ($sync.WPFCrysisStatusText) {
                        $sync.WPFCrysisStatusText.Text = "Secili Crysis islemlerinden biri basarisiz oldu; gunlugu inceleyin."
                        $sync.WPFCrysisStatusText.Foreground = "#FF5555"
                    }
                }
            } finally {
                $sync.ProcessRunning = $false
            }
        } | Out-Null
    } catch {
        $sync.ProcessRunning = $false
        Write-KaanUiLog -Level "ERROR" -Component "Crysis" -Message "Arka plan islemi baslatilamadi: $($_.Exception.Message)"
        Set-WinUtilTweaksProgressIndicator -Visible $true -Label "Crysis islemi baslatilamadi" -Percent 100
        Update-KaanUiDispatch {
            if ($sync.WPFCrysisStatusText) {
                $sync.WPFCrysisStatusText.Text = "Secili Crysis islemleri baslatilamadi."
                $sync.WPFCrysisStatusText.Foreground = "#FF5555"
            }
        }
    }
}

function Invoke-WPFCrysisSelection {
    <#
    .SYNOPSIS
        Crysis panel secimlerini ve islemlerini calistirir.
    #>
    [CmdletBinding()]
    param([switch]$Undo, [string]$Preset)
    if ($Preset) { Set-WPFCrysisPresetSelection -Preset $Preset }
    else { Invoke-WPFCrysisSelectedTweaks -Undo:$Undo }
}
