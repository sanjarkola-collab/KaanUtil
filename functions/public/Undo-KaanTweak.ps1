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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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

    if ($resolved.ConfigName -eq "crysistweaks" -or ($resolved.ConfigName -eq "crysisconfig" -and [string]$tweak.function -eq "Invoke-KaanCrysisTweak")) {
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
        $undoKind = if (Get-Command -Name 'Get-KaanCrysisConfigUndoKind' -ErrorAction SilentlyContinue) {
            Get-KaanCrysisConfigUndoKind -ActionKey $resolvedTweakKey
        } else { $null }

        if ($null -eq $undoKind) {
            if (@($tweak.Tags) -contains "Read-Only") {
                Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$tweakName salt okunurdur; geri alinacak bir degisiklik yok."
                return $true
            }
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu islem icin geri alma yolu TANIMLI DEGIL: $tweakName"
            return $false
        }

        try {
            $undoResult = Invoke-KaanCrysisConfigAction -ActionKey $resolvedTweakKey -Undo -DryRun:$isDryRun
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

    # LIFO teardown: UndoScript -> service -> registry
    $undoScripts = if ($tweak.PSObject.Properties['UndoScript']) { @($tweak.UndoScript) } else { @() }
    foreach ($scriptText in $undoScripts) {
        if ([string]::IsNullOrWhiteSpace([string]$scriptText)) { continue }
        $executedSteps++
        if (-not (Invoke-KaanTweakScript -ScriptText ([string]$scriptText) -Name $resolvedTweakKey -DryRun:$isDryRun)) { $success = $false }
    }

    $undoSvcs = if ($tweak.PSObject.Properties['service']) { @($tweak.service) } else { @() }
    foreach ($svc in $undoSvcs) {
        if ($null -eq $svc) { continue }
        $executedSteps++
        $origType = if ($svc.PSObject.Properties['OriginalType'] -and -not [string]::IsNullOrWhiteSpace([string]$svc.OriginalType)) { [string]$svc.OriginalType } else { $null }
        if ([string]::IsNullOrWhiteSpace($origType)) {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Servis ($($svc.Name)) icin OriginalType tanimli degil; koruyucu olarak atlandi."
            continue
        }
        $res = Set-KaanService -Name $svc.Name -StartupType $origType -DryRun:$isDryRun
        if (-not $res) {
            $svcErr = $null
            $svcCheck = Get-Service -Name ([string]$svc.Name) -ErrorAction SilentlyContinue -ErrorVariable svcErr
            $isMissing = ($null -eq $svcCheck) -and (@($svcErr | Where-Object { $_.CategoryInfo.Category -eq [System.Management.Automation.ErrorCategory]::ObjectNotFound }).Count -gt 0)
            if (-not $isMissing) { $success = $false }
        }
    }

    $undoRegs = if ($tweak.PSObject.Properties['registry']) { @($tweak.registry) } else { @() }
    foreach ($reg in $undoRegs) {
        if ($null -eq $reg -or ($reg.PSObject.Properties['Values'] -and $null -ne $reg.Values)) { continue }
        $executedSteps++
        $origVal = if ($reg.PSObject.Properties['OriginalValue'] -and $null -ne $reg.OriginalValue) { $reg.OriginalValue } else { "<RemoveEntry>" }
        $regType = if ($reg.PSObject.Properties['Type'] -and -not [string]::IsNullOrWhiteSpace([string]$reg.Type)) { [string]$reg.Type } else { 'DWord' }
        $res = Set-KaanRegistry -Path $reg.Path -Name $reg.Name -Type $regType -Value $origVal -Owner $resolvedTweakKey -DryRun:$isDryRun
        if (-not $res) { $success = $false }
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
