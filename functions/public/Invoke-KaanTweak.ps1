function Invoke-KaanTweak {
    <#
    .SYNOPSIS
        Belirtilen Windows optimizasyon ve debloat ayarini uygular.
    .DESCRIPTION
        Kisa kimlikleri, eski anahtarlari ve tum yapilandirmalardaki (tweaks, crysistweaks,
        crysisconfig, feature, appx) anahtarlari Resolve-KaanTweakId ile cozer ve ayari kendi
        motoruna devreder. Birden cok ayara bolunmus eski bir anahtar her birini sirayla uygular.
        Hicbir adim calismadiysa veya bir adim dogrulanamadiysa basari BILDIRILMEZ.

        Kullandigi yardimcilar functions/private altindadir: Resolve-KaanTweakId,
        Invoke-KaanTweakFunction, Invoke-KaanTweakScript, Set-KaanComboTweakState,
        Clear-KaanTempFiles ve Test-KaanActionFailed.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $false, Position = 0)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$TweakId = "",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ([string]::IsNullOrWhiteSpace($TweakId)) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecersiz veya bos TweakId saglandi."
        return $false
    }

    $targets = @(Resolve-KaanTweakId -TweakId $TweakId)
    if ($targets.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak tanimi bulunamadi: $TweakId"
        return $false
    }

    # An old key whose setting is now owned by several entries runs each of them.
    if ($targets.Count -gt 1) {
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$TweakId artik $($targets.Count) ayara bolunmus: $(@($targets | ForEach-Object { $_.Key }) -join ', ')"
        $allApplied = $true
        foreach ($target in $targets) {
            $stepResult = Invoke-KaanTweak -TweakId $target.Key -DryRun:$isDryRun
            if (@($stepResult)[-1] -ne $true) { $allApplied = $false }
        }
        return $allApplied
    }

    $resolved = $targets[0]
    $tweak = $resolved.Entry
    $resolvedTweakKey = $resolved.Key
    $tweakName = if ($tweak.Content -is [string] -and $tweak.Content) { $tweak.Content } else { $resolvedTweakKey }

    if ($null -ne $tweak -and (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)) {
        $compat = Test-KaanTweakOsCompatibility -TweakEntry $tweak -TweakKey $resolvedTweakKey
        $isCompat = if ($null -ne $compat -and $null -ne $compat.PSObject.Properties['Compatible']) {
            [bool]$compat.Compatible
        } elseif ($null -ne $compat -and $null -ne $compat.PSObject.Properties['IsCompatible']) {
            [bool]$compat.IsCompatible
        } else {
            $true
        }
        if (-not $isCompat) {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak skipped ($resolvedTweakKey): $($compat.Reason)"
            return $true
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "Tweak uygulaniyor: $tweakName..."

    $hasTxHelpers = [bool](Get-Command -Name 'Start-KaanRevertTransaction' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Add-KaanRevertStep' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Complete-KaanRevertTransaction' -ErrorAction SilentlyContinue)
    $hasScriptTx = (Test-Path -LiteralPath 'variable:script:KaanActiveRevertTx') -and ($null -ne $script:KaanActiveRevertTx)
    $hasActiveTx = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) -or $hasScriptTx
    $localTx = $null
    if (-not $isDryRun -and $hasTxHelpers -and -not $hasActiveTx -and (@('crysistweaks', 'tweaks') -contains $resolved.ConfigName -or ($resolved.ConfigName -eq 'crysisconfig' -and [string]$tweak.function -eq 'Invoke-KaanCrysisTweak'))) {
        try { $localTx = Start-KaanRevertTransaction -Name $resolvedTweakKey } catch { $localTx = $null }
    }

    try {
    switch ($resolved.ConfigName) {
        "crysistweaks" {
            try {
                $customHandled = Invoke-KaanCrysisTweak -TweakKey $resolvedTweakKey -DryRun:$isDryRun
                if ($customHandled -ne $true) {
                    Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak basarisiz sonuc bildirdi: $resolvedTweakKey"
                    return $false
                }
                return $true
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
                return $false
            }
        }
        "crysisconfig" {
            if ([string]$tweak.function -eq "Invoke-KaanCrysisTweak") {
                try {
                    $customHandled = Invoke-KaanCrysisTweak -TweakKey $resolvedTweakKey -DryRun:$isDryRun
                    if ($customHandled -ne $true) {
                        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "CrysisConfig tweak basarisiz sonuc bildirdi: $resolvedTweakKey"
                        return $false
                    }
                    return $true
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "CrysisConfig tweak calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
                    return $false
                }
            }
            try {
                $actionResult = Invoke-KaanCrysisConfigAction -ActionKey $resolvedTweakKey -DryRun:$isDryRun
                return (-not (Test-KaanActionFailed $actionResult))
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "CrysisConfig islemi calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
                return $false
            }
        }
        "appx" {
            # appx.json is the one owner of AppX removal (the AppX tab uses the same entries).
            $packageId = [string]$tweak.PackageId
            if ([string]::IsNullOrWhiteSpace($packageId)) {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$resolvedTweakKey icin PackageId tanimli degil."
                return $false
            }
            if (Get-Command -Name 'Test-KaanAppxProtected' -ErrorAction SilentlyContinue) {
                if ((Test-KaanAppxProtected -PackageIdOrKey $resolvedTweakKey) -or (Test-KaanAppxProtected -PackageIdOrKey $packageId)) {
                    Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Korumali AppX paketi kaldirilamaz (atlandi): $tweakName ($packageId)"
                    return $false
                }
            }
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] AppX paketi kaldirilacak: $tweakName ($packageId)"
                return $true
            }
            if (Get-Command -Name 'Import-KaanAppxCompatModule' -ErrorAction SilentlyContinue) {
                Import-KaanAppxCompatModule
            }
            try {
                Remove-WinUtilAPPX -Name $packageId | Out-Null
                Remove-WinUtilProvisionedAPPX -PackageList @($packageId) | Out-Null
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "AppX paketi kaldirilamadi ($packageId): $($_.Exception.Message)"
                return $false
            }
            # Remove-WinUtilAPPX reports nothing; what is still installed is the verdict.
            $remaining = @(Get-AppxPackage -Name "*$packageId*" -AllUsers -ErrorAction SilentlyContinue)
            if ($remaining.Count -gt 0) {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "AppX paketi hala kurulu: $($remaining[0].PackageFullName)"
                return $false
            }
            Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "AppX paketi kaldirildi: $tweakName ($packageId)"
            return $true
        }
    }

    # tweaks.json comboboxes: only a state name says what to write
    if ([string]::Equals([string]$tweak.Type, "Combobox", [System.StringComparison]::OrdinalIgnoreCase)) {
        if ([string]::IsNullOrWhiteSpace($resolved.State)) {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$resolvedTweakKey bir acilir listedir; hangi durumun uygulanacagi belirtilmedi."
            return $false
        }
        return (Set-KaanComboTweakState -TweakKey $resolvedTweakKey -State $resolved.State -DryRun:$isDryRun)
    }

    # The one temp cleanup implementation (the tweaks.json InvokeScript calls it as well)
    if ([string]::Equals($resolvedTweakKey, "WPFTweaksDeleteTempFiles", [System.StringComparison]::OrdinalIgnoreCase)) {
        return (Clear-KaanTempFiles -DryRun:$isDryRun)
    }

    if ($tweak.function) {
        return (Invoke-KaanTweakFunction -Name ([string]$tweak.function) -Label $tweakName -DryRun:$isDryRun)
    }

    # Windows optional features have their own engine
    if ($tweak.PSObject.Properties['feature']) {
        return [bool](Invoke-KaanFeatureInstall -FeatureKey $resolvedTweakKey -DryRun:$isDryRun)
    }

    # SILENT SUCCESS (measured): this runner used to handle only registry and service, while
    # many tweaks.json entries carry InvokeScript and some nothing else. It then logged success
    # without doing anything. $executedSteps counts steps that really ran; zero means no
    # success is reported.
    $success = $true
    $executedSteps = 0

    $editionCategory = ''
    if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
        try {
            $sysProf = Get-KaanSystemProfile
            if ($null -ne $sysProf -and $null -ne $sysProf.OS -and $null -ne $sysProf.OS.PSObject.Properties['EditionCategory']) {
                $editionCategory = [string]$sysProf.OS.EditionCategory
            }
        } catch {
            $editionCategory = ''
        }
    }

    foreach ($reg in @($tweak.registry)) {
        if ($null -eq $reg -or $null -ne $reg.Values) { continue }
        $executedSteps++
        if (-not $isDryRun -and $hasTxHelpers) {
            $regType = if ($reg.Type) { [string]$reg.Type } else { 'DWord' }
            try { $null = Add-KaanRevertStep -TweakKey $resolvedTweakKey -Type 'Registry' -Path ([string]$reg.Path) -Name ([string]$reg.Name) -OriginalKind $regType } catch { Write-Verbose $_.Exception.Message }
        }
        $targetVal = $reg.Value
        if ([string]::Equals([string]$reg.Name, 'AllowTelemetry', [System.StringComparison]::OrdinalIgnoreCase) -and [string]$targetVal -eq '0') {
            if ($editionCategory -in @('Home', 'Pro')) {
                $targetVal = '1'
                Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "AllowTelemetry ($editionCategory surumu): 1 (Gerekli) uygulanacak; 0 yalniz Enterprise/Education/LTSC icindir."
            }
        }
        $regTypeResolved = if ($reg.PSObject.Properties['Type'] -and -not [string]::IsNullOrWhiteSpace([string]$reg.Type)) { [string]$reg.Type } else { 'DWord' }
        $res = Set-KaanRegistry -Path $reg.Path -Name $reg.Name -Type $regTypeResolved -Value $targetVal -Owner $resolvedTweakKey -DryRun:$isDryRun
        if (-not $res) { $success = $false }
    }

    foreach ($svc in @($tweak.service)) {
        if ($null -eq $svc) { continue }
        $executedSteps++
        if (-not $isDryRun -and $hasTxHelpers) {
            try { $null = Add-KaanRevertStep -TweakKey $resolvedTweakKey -Type 'Service' -Name ([string]$svc.Name) } catch { Write-Verbose $_.Exception.Message }
        }
        $res = Set-KaanService -Name $svc.Name -StartupType $svc.StartupType -DryRun:$isDryRun
        if (-not $res) {
            $svcErr = $null
            $svcCheck = Get-Service -Name ([string]$svc.Name) -ErrorAction SilentlyContinue -ErrorVariable svcErr
            $isMissing = ($null -eq $svcCheck) -and (@($svcErr | Where-Object { $_.CategoryInfo.Category -eq [System.Management.Automation.ErrorCategory]::ObjectNotFound }).Count -gt 0)
            if (-not $isMissing) { $success = $false }
        }
    }

    foreach ($scriptText in @($tweak.InvokeScript)) {
        if ([string]::IsNullOrWhiteSpace([string]$scriptText)) { continue }
        $executedSteps++
        if (-not (Invoke-KaanTweakScript -ScriptText ([string]$scriptText) -Name $resolvedTweakKey -DryRun:$isDryRun)) { $success = $false }
    }

    if ($executedSteps -eq 0) {
        $fieldList = ($tweak.PSObject.Properties.Name | Sort-Object) -join ', '
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu tweak icin uygulanabilir adim bulunamadi, DESTEKLENMIYOR: $tweakName (alanlar: $fieldList)"
        return $false
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak basariyla tamamlandi: $tweakName ($executedSteps adim)"
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak tamamlanamadi: $tweakName"
    }
    return $success
    } finally {
        if ($null -ne $localTx) {
            try {
                $null = Complete-KaanRevertTransaction -Transaction $localTx
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Backup" -Message "Anlik geri alma yedegi yazilamadi ($resolvedTweakKey): $($_.Exception.Message)"
            }
        }
    }
}
