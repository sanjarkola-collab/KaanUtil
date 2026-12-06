function Undo-KaanTweak {
    <#
    .SYNOPSIS
        Uygulanmis bir Windows optimizasyon veya debloat ayarini geri alir.
    .DESCRIPTION
        Kimligi Invoke-KaanTweak ile AYNI sekilde cozer (Resolve-KaanTweakId) ve ayarin kendi
        geri alma yolunu calistirir. Birden cok ayara bolunmus eski bir anahtar her birini
        ters sirayla geri alir. Geri alma yolu tanimli olmayan bir ayar icin basari
        BILDIRILMEZ.

        Kullandigi yardimcilar functions/private altindadir: Resolve-KaanTweakId,
        Invoke-KaanTweakFunction, Invoke-KaanTweakScript, Set-KaanComboTweakState ve
        Test-KaanActionFailed.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$TweakId,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $targets = @(Resolve-KaanTweakId -TweakId $TweakId)
    if ($targets.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak tanimi bulunamadi: $TweakId"
        return $false
    }

    if ($targets.Count -gt 1) {
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$TweakId artik $($targets.Count) ayara bolunmus; her biri geri aliniyor."
        $allUndone = $true
        for ($index = $targets.Count - 1; $index -ge 0; $index--) {
            $stepResult = Undo-KaanTweak -TweakId $targets[$index].Key -DryRun:$isDryRun
            if (@($stepResult)[-1] -ne $true) { $allUndone = $false }
        }
        return $allUndone
    }

    $resolved = $targets[0]
    $tweak = $resolved.Entry
    $resolvedTweakKey = $resolved.Key
    $tweakName = if ($tweak.Content -is [string] -and $tweak.Content) { $tweak.Content } else { $resolvedTweakKey }
    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "Tweak geri aliniyor: $tweakName..."

    if ($resolved.ConfigName -eq "crysistweaks") {
        try {
            $customHandled = Invoke-KaanCrysisTweak -TweakKey $resolvedTweakKey -Undo -DryRun:$isDryRun
            if ($customHandled -ne $true) {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak geri alma basarisiz sonuc bildirdi: $resolvedTweakKey"
                return $false
            }
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak geri alma calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
            return $false
        }
    }

    if ($resolved.ConfigName -eq "crysisconfig") {
        # CrysisConfig eylemlerinin cogu kendi geri alma girdisine sahiptir (ayni ExclusiveGroup).
        $undoActions = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $undoActions["WPFCrysisPublicDoH"] = "RestoreDnsState"
        $undoActions["WPFCrysisQuad9DoH"] = "RestoreDnsState"
        $undoActions["WPFCrysisAdGuardDoH"] = "RestoreDnsState"
        $undoActions["WPFCrysisPublicDoHStrict"] = "RestoreDnsState"
        $undoActions["WPFCrysisNextDnsDoH"] = "RestoreDnsState"
        $undoActions["WPFCrysisNextDnsStrict"] = "RestoreDnsState"
        # WPFCrysisPurgeNonNextDns's undo is Get-KaanCrysisConfigUndoKind's call: the saved DNS state, else the DHCP reset
        $undoActions["WPFCrysisPurgeNonNextDns"] = "SelfUndo"
        $undoActions["WPFCrysisCloudflareDoH"] = "RestoreDnsState"
        $undoActions["WPFDeployCanarySentry"] = "WPFRemoveCanarySentry"
        $undoActions["WPFSetKaanWallpaper"] = "WPFResetKaanWallpaper"
        $undoActions["WPFCrysisKaanSysmon"] = "WPFUninstallSysmon"
        $undoActions["WPFCrysisSysmonModular"] = "WPFUninstallSysmon"
        foreach ($dpiKey in @("WPFAutoSelectDpi", "WPFDpiTurkTelekom", "WPFDpiTurkNet", "WPFDpiSuperonline", "WPFDpiVodafone", "WPFDpiMillenicom", "WPFDpiKablonet", "WPFDpiTurkiyeGenel", "WPFDpiTurkNetTtl4", "WPFDpiSuperonlineAlt4", "WPFDpiAggressive", "WPFDpiBlacklistOnly")) {
            $undoActions[$dpiKey] = "WPFDpiStop"
        }

        $undoAction = $null
        if (-not $undoActions.TryGetValue($resolvedTweakKey, [ref]$undoAction)) {
            if (@($tweak.Tags) -contains "Read-Only") {
                Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$tweakName salt okunurdur; geri alinacak bir degisiklik yok."
                return $true
            }
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu islem icin geri alma yolu TANIMLI DEGIL: $tweakName"
            return $false
        }

        try {
            $undoResult = switch ($undoAction) {
                "RestoreDnsState" { Restore-KaanDnsState -DryRun:$isDryRun }
                "SelfUndo" { Invoke-KaanCrysisConfigAction -ActionKey $resolvedTweakKey -Undo -DryRun:$isDryRun }
                default { Invoke-KaanCrysisConfigAction -ActionKey $undoAction -DryRun:$isDryRun }
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Geri alma calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
            return $false
        }
        return (-not (Test-KaanActionFailed $undoResult))
    }

    if ($resolved.ConfigName -eq "appx") {
        $storeHint = if ([string]::IsNullOrWhiteSpace([string]$tweak.StoreId)) { "" } else { " (Microsoft Store kimligi: $($tweak.StoreId))" }
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Kaldirilan AppX paketi otomatik geri yuklenemez: $tweakName. Microsoft Store'dan yeniden kurulabilir$storeHint."
        return $false
    }

    # Legacy keys merged into a combobox: undo selects the combobox's default state
    if ([string]::Equals([string]$tweak.Type, "Combobox", [System.StringComparison]::OrdinalIgnoreCase)) {
        if ([string]::IsNullOrWhiteSpace($resolved.UndoState)) {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$resolvedTweakKey bir acilir listedir; geri donulecek durum belirtilmedi."
            return $false
        }
        return (Set-KaanComboTweakState -TweakKey $resolvedTweakKey -State $resolved.UndoState -DryRun:$isDryRun)
    }

    if ($tweak.UndoFunction) {
        return (Invoke-KaanTweakFunction -Name ([string]$tweak.UndoFunction) -Label $tweakName -DryRun:$isDryRun)
    }

    if ($tweak.PSObject.Properties['feature']) {
        return [bool](Invoke-KaanFeatureInstall -FeatureKey $resolvedTweakKey -Uninstall -DryRun:$isDryRun)
    }

    $success = $true
    # SILENT SUCCESS (mirror of Invoke-KaanTweak): UndoScript steps count, and an entry with
    # no undo step at all (AppX removal, one-shot scripts) is reported as not reversible.
    $executedSteps = 0

    foreach ($reg in @($tweak.registry)) {
        if ($null -eq $reg -or $null -ne $reg.Values) { continue }
        $executedSteps++
        $origVal = if ($reg.PSObject.Properties['OriginalValue']) { $reg.OriginalValue } else { "<RemoveEntry>" }
        $res = Set-KaanRegistry -Path $reg.Path -Name $reg.Name -Type $reg.Type -Value $origVal -Owner $resolvedTweakKey -DryRun:$isDryRun
        if (-not $res) { $success = $false }
    }

    foreach ($svc in @($tweak.service)) {
        if ($null -eq $svc) { continue }
        $executedSteps++
        $origType = if ($svc.PSObject.Properties['OriginalType']) { $svc.OriginalType } else { "Automatic" }
        $res = Set-KaanService -Name $svc.Name -StartupType $origType -DryRun:$isDryRun
        if (-not $res) {
            if ($null -ne (Get-Service -Name ([string]$svc.Name) -ErrorAction SilentlyContinue)) { $success = $false }
        }
    }

    foreach ($scriptText in @($tweak.UndoScript)) {
        if ([string]::IsNullOrWhiteSpace([string]$scriptText)) { continue }
        $executedSteps++
        if (-not (Invoke-KaanTweakScript -ScriptText ([string]$scriptText) -Name $resolvedTweakKey -DryRun:$isDryRun)) { $success = $false }
    }

    if ($executedSteps -eq 0) {
        $fieldList = ($tweak.PSObject.Properties.Name | Sort-Object) -join ', '
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu tweak icin geri alma adimi TANIMLI DEGIL: $tweakName (alanlar: $fieldList)"
        return $false
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak basariyla geri alindi: $tweakName ($executedSteps adim)"
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak geri alinamadi: $tweakName"
    }
    return $success
}
