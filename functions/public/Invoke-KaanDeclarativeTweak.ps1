function Get-KaanDeclarativeTweakConfig {
    <#
    .SYNOPSIS
        Bir tweak anahtarinin bildirimsel yapilandirmasini dondurur.
    .DESCRIPTION
        crysistweaks.json ve crysisconfig.json icinde aranir. registry / service /
        ScheduledTask alanlarina ek olarak istege bagli InvokeScript / UndoScript
        adimlarini LIFO sirasiyla calistirir (-DryRun kipinde yalniz loglar).
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$TweakKey
    )

    if ([string]::IsNullOrWhiteSpace($TweakKey)) { return $null }
    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    if ($null -eq $syncRef -or -not $syncRef.configs) { return $null }

    if ($TweakKey.StartsWith('_', [System.StringComparison]::Ordinal)) { return $null }
    foreach ($cfgName in @('crysistweaks', 'crysisconfig')) {
        $config = if ($syncRef.configs -is [System.Collections.IDictionary]) {
            if ($syncRef.configs.Contains($cfgName)) { $syncRef.configs[$cfgName] } else { $null }
        } else {
            $cp = $syncRef.configs.PSObject.Properties[$cfgName]
            if ($null -ne $cp) { $cp.Value } else { $null }
        }
        if ($null -eq $config) { continue }
        if ($config -is [System.Collections.IDictionary]) {
            if ($config.Contains($TweakKey)) { return $config[$TweakKey] }
        } else {
            $property = $config.PSObject.Properties[$TweakKey]
            if ($property) { return $property.Value }
        }
    }

    return $null
}

function Test-KaanDeclarativeTweak {
    <#
    .SYNOPSIS
        Bir tweak'in TAMAMEN bildirimsel (JSON ile tanimli) olup olmadigini soyler.
    .DESCRIPTION
        Bildirimsel tweak, etkisini yalniz JSON'daki registry / service /
        ScheduledTask alanlarindan alan tweaktir. Boyle bir tweak icin
        Invoke-KaanCrysisTweak switch'ine el yazimi bir dal EKLENMEZ; motor
        yapilandirmayi dogrudan uygular.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$TweakKey
    )

    if ([string]::IsNullOrWhiteSpace($TweakKey)) { return $false }
    $config = Get-KaanDeclarativeTweakConfig -TweakKey $TweakKey
    if ($null -eq $config) { return $false }

    foreach ($field in @('registry', 'service', 'ScheduledTask', 'InvokeScript', 'UndoScript')) {
        $property = $config.PSObject.Properties[$field]
        if ($property -and @($property.Value).Count -gt 0) { return $true }
    }

    return $false
}

function Invoke-KaanDeclarativeTweak {
    <#
    .SYNOPSIS
        Tamamen bildirimsel bir tweak'in tum registry/service/task etkilerini uygular veya geri alir.
    .DESCRIPTION
        Switch dali YAZMADAN yeni tweak eklemeyi saglayan evrensel yururcuk motoru:
          - registry: "OriginalValue" alani yazilir. "<RemoveEntry>" degeri "bu
            deger Windows varsayilaninda YOKTUR, sil" anlamina gelir.
          - service:  "OriginalType" alani uygulanir.
          - ScheduledTask: "OriginalState" alani uygulanir.

        AppX kaldirma bu motorda YOKTUR; tek sahibi config/appx.json'dur (AppX sekmesi ve
        Invoke-KaanTweak ayni girdileri kullanir).

        Tum yazmalar DryRun'a saygi duyan Set-KaanRegistry / Set-KaanService
        uzerinden yapilir; boylece simulasyon kipinde hicbir sey degismez.
    .OUTPUTS
        [bool] Tum adimlar basariliysa $true.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$TweakKey,
        [switch]$Undo,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $isDryRun = $DryRun -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($TweakKey)) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecersiz veya bos TweakKey saglandi."
        return $false
    }
    $config = Get-KaanDeclarativeTweakConfig -TweakKey $TweakKey
    if ($null -eq $config) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bildirimsel tweak yapilandirmasi bulunamadi: $TweakKey"
        return $false
    }

    if (-not $Undo -and (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)) {
        $compat = Test-KaanTweakOsCompatibility -TweakEntry $config -TweakKey $TweakKey
        $isCompat = if ($null -ne $compat -and $null -ne $compat.PSObject.Properties['Compatible']) {
            [bool]$compat.Compatible
        } elseif ($null -ne $compat -and $null -ne $compat.PSObject.Properties['IsCompatible']) {
            [bool]$compat.IsCompatible
        } else {
            $true
        }
        if (-not $isCompat) {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak skipped ($TweakKey): $($compat.Reason)"
            return $true
        }
    }

    $action = if ($Undo) { "Geri aliniyor" } else { "Uygulaniyor" }
    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$action (bildirimsel): $TweakKey"

    $hasTxHelpers = [bool](Get-Command -Name 'Start-KaanRevertTransaction' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Add-KaanRevertStep' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Complete-KaanRevertTransaction' -ErrorAction SilentlyContinue)
    $scriptActiveTx = if (Test-Path -LiteralPath 'variable:script:KaanActiveRevertTx' -ErrorAction SilentlyContinue) { $script:KaanActiveRevertTx } else { $null }
    $hasActiveTx = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef.Contains('KaanActiveRevertTx') -and $null -ne $syncRef['KaanActiveRevertTx']) -or ($null -ne $scriptActiveTx)
    $localTx = $null
    if (-not $Undo -and -not $isDryRun -and $hasTxHelpers -and -not $hasActiveTx) {
        try { $localTx = Start-KaanRevertTransaction -Name $TweakKey } catch { $localTx = $null }
    }

    try {
    $failed = 0
    $applied = 0

    $invokeScriptSteps = {
        param([string]$StepProperty)
        $stepApplied = 0
        $stepFailed = 0
        $prop = $config.PSObject.Properties[$StepProperty]
        if (-not $prop -or $null -eq $prop.Value) {
            return [pscustomobject]@{ Applied = 0; Failed = 0 }
        }
        foreach ($scriptText in @($prop.Value)) {
            $s = [string]$scriptText
            if ([string]::IsNullOrWhiteSpace($s)) { continue }
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Betik adimi calistirilacak ($TweakKey / $StepProperty)"
                $stepApplied++
                continue
            }
            try {
                if (Get-Command -Name 'Invoke-KaanTweakScript' -ErrorAction SilentlyContinue) {
                    $stepOk = [bool](Invoke-KaanTweakScript -ScriptText $s -Name "$TweakKey/$StepProperty" -DryRun:$false)
                    if ($stepOk) {
                        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Betik adimi tamamlandi ($TweakKey / $StepProperty)."
                        $stepApplied++
                    } else {
                        $stepFailed++
                    }
                } else {
                    $global:LASTEXITCODE = 0
                    $stepErrs = @(& ([scriptblock]::Create($s)) 2>&1 | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
                    $stepEc = $global:LASTEXITCODE
                    if (($null -ne $stepEc -and $stepEc -ne 0 -and $stepEc -notin @(-1978335189, -1978335135)) -or $stepErrs.Count -gt 0) {
                        $errMsg = if ($stepErrs.Count -gt 0) { $stepErrs[0].Exception.Message } else { "Cikis kodu: $stepEc" }
                        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik adimi basarisiz ($TweakKey / $StepProperty): $errMsg"
                        $stepFailed++
                    } else {
                        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Betik adimi tamamlandi ($TweakKey / $StepProperty)."
                        $stepApplied++
                    }
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik adimi basarisiz ($TweakKey / $StepProperty): $($_.Exception.Message)"
                $stepFailed++
            }
        }
        return [pscustomobject]@{ Applied = $stepApplied; Failed = $stepFailed }
    }

    # LIFO: UndoScript runs BEFORE reverting registry/service/tasks
    if ($Undo) {
        $undoCounts = & $invokeScriptSteps 'UndoScript'
        $applied += [int]$undoCounts.Applied
        $failed += [int]$undoCounts.Failed
    }

    # ---- 1. Registry ----
    foreach ($item in @($config.registry)) {
        if ($null -eq $item) { continue }
        $value = if ($Undo) { $item.OriginalValue } else { $item.Value }
        if ($null -eq $value) {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "$TweakKey icin $($item.Path)\$($item.Name) degeri tanimsiz; atlandi."
            continue
        }

        $type = if ([string]::IsNullOrWhiteSpace([string]$item.Type)) { "DWord" } else { [string]$item.Type }
        if (-not $Undo -and -not $isDryRun -and $hasTxHelpers) {
            try { $null = Add-KaanRevertStep -TweakKey $TweakKey -Type 'Registry' -Path ([string]$item.Path) -Name ([string]$item.Name) -OriginalKind $type } catch { Write-Verbose $_.Exception.Message }
        }
        if ([string]$value -eq '<RemoveEntry>' -and [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$item.Name)) {
            # Set-KaanRegistry removes with Remove-ItemProperty, which reads '*' in a value name
            # as a wildcard and would delete every value of the key (ModuleLogging\ModuleNames
            # holds one value named '*'). Only the value itself is removed here.
            $literalPath = [string]$item.Path
            if ($literalPath -match '^(?:(?:Microsoft\.PowerShell\.Core\\)?Registry::)?(?:HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
                $rTarget = Resolve-KaanRegistryTarget -Path $literalPath
                if ($rTarget -and $rTarget.Ok -and -not [string]::IsNullOrWhiteSpace($rTarget.ResolvedPath)) {
                    $literalPath = $rTarget.ResolvedPath
                }
            }
            $literalName = [string]$item.Name
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Registry" -Message "[DryRun] Silinecek (yalniz bu deger): $literalPath\$literalName"
                $result = $true
            } else {
                $result = Invoke-KaanGuardedRegistryWrite -Path $literalPath -Name $literalName -Owner $TweakKey -Write {
                    $hiveMatch = [regex]::Match($literalPath, '^(?:(?:Microsoft\.PowerShell\.Core\\)?Registry::)?(?:(?<hive>HKLM|HKCU):\\|HKEY_USERS\\(?<sid>S-1-5-[0-9-]+)\\)(?<subKey>.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
                    if (-not $hiveMatch.Success) {
                        Write-KaanUiLog -Level "ERROR" -Component "Registry" -Message "Desteklenmeyen kayit defteri yolu: $literalPath"
                        return $false
                    }
                    $subKey = $hiveMatch.Groups['subKey'].Value
                    if ($hiveMatch.Groups['sid'].Success) {
                        $baseKey = [Microsoft.Win32.Registry]::Users
                        $subKey = $hiveMatch.Groups['sid'].Value + '\' + $subKey
                    } else {
                        $baseKey = if ([string]::Equals($hiveMatch.Groups['hive'].Value, 'HKLM', [System.StringComparison]::OrdinalIgnoreCase)) { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
                    }
                    $openedKey = $null
                    try {
                        $openedKey = $baseKey.OpenSubKey($subKey, $true)
                        if ($null -eq $openedKey) { return $true }
                        $openedKey.DeleteValue($literalName, $false)
                        $stillPresent = @($openedKey.GetValueNames() | Where-Object { [string]::Equals($_, $literalName, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                        if ($stillPresent) {
                            Write-KaanUiLog -Level "ERROR" -Component "Registry" -Message "Registry degeri silinemedi: $literalPath\$literalName"
                            return $false
                        }
                        Write-KaanUiLog -Level "SUCCESS" -Component "Registry" -Message "Registry degeri kaldirildi (yalniz bu deger): $literalPath\$literalName"
                        return $true
                    } catch {
                        Write-KaanUiLog -Level "ERROR" -Component "Registry" -Message "Registry silme hatasi ($literalPath\$literalName): $($_.Exception.Message)"
                        return $false
                    } finally {
                        if ($null -ne $openedKey) { $openedKey.Dispose() }
                    }
                }
            }
        } else {
            $result = Set-KaanRegistry -Path ([string]$item.Path) -Name ([string]$item.Name) -Type $type -Value $value -Owner $TweakKey -DryRun:$isDryRun
        }
        if (Test-KaanActionFailed $result) { $failed++ } else { $applied++ }
    }

    # ---- 2. Servisler ----
    foreach ($item in @($config.service)) {
        if ($null -eq $item) { continue }
        $startupType = if ($Undo) { [string]$item.OriginalType } else { [string]$item.StartupType }
        if ([string]::IsNullOrWhiteSpace($startupType)) { continue }

        if (-not $Undo -and -not $isDryRun -and $hasTxHelpers) {
            try { $null = Add-KaanRevertStep -TweakKey $TweakKey -Type 'Service' -Name ([string]$item.Name) } catch { Write-Verbose $_.Exception.Message }
        }
        $result = Set-KaanService -Name ([string]$item.Name) -StartupType $startupType -DryRun:$isDryRun
        # Sistemde olmayan bir servis hata degildir (surum farki); Set-KaanService
        # zaten uyari birakir. Yalnizca gercek yapilandirma hatalari sayilir.
        if (Test-KaanActionFailed $result) {
            $svcErr = $null
            $svcFound = Get-Service -Name ([string]$item.Name) -ErrorAction SilentlyContinue -ErrorVariable svcErr
            $isMissingSvc = ($null -eq $svcFound) -and (@($svcErr | Where-Object { $_.CategoryInfo.Category -eq [System.Management.Automation.ErrorCategory]::ObjectNotFound }).Count -gt 0 -or @($svcErr).Count -eq 0)
            if ($isMissingSvc -and @($svcErr | Where-Object { $_.CategoryInfo.Category -ne [System.Management.Automation.ErrorCategory]::ObjectNotFound }).Count -eq 0) { continue }
            $failed++
        } else {
            $applied++
        }
    }

    # ---- 3. Zamanlanmis gorevler ----
    foreach ($item in @($config.ScheduledTask)) {
        if ($null -eq $item) { continue }
        $state = if ($Undo) { [string]$item.OriginalState } else { [string]$item.State }
        if ([string]::IsNullOrWhiteSpace($state)) { continue }

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Zamanlanmis gorev: $($item.Name) -> $state"
            $applied++
            continue
        }

        try {
            $taskName = Split-Path ([string]$item.Name) -Leaf
            $taskPath = Split-Path ([string]$item.Name) -Parent
            if ([string]::IsNullOrWhiteSpace($taskPath)) { $taskPath = "\" }
            if (-not $taskPath.EndsWith("\")) { $taskPath += "\" }

            $task = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
            if ($null -eq $task) {
                Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Zamanlanmis gorev bulunamadi, atlandi: $($item.Name)"
                continue
            }

            if (-not $Undo -and $hasTxHelpers) {
                try { $null = Add-KaanRevertStep -TweakKey $TweakKey -Type 'ScheduledTask' -Path $taskPath -Name $taskName -Target ([string]$item.Name) -OriginalState ([string]$task.State) } catch { Write-Verbose $_.Exception.Message }
            }

            if ($state -eq "Disabled") { Disable-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction Stop | Out-Null }
            else { Enable-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction Stop | Out-Null }

            Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Zamanlanmis gorev: $($item.Name) -> $state"
            $applied++
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Zamanlanmis gorev degistirilemedi ($($item.Name)): $($_.Exception.Message)"
            $failed++
        }
    }

    # LIFO: InvokeScript runs AFTER applying registry/service/tasks
    if (-not $Undo) {
        $invCounts = & $invokeScriptSteps 'InvokeScript'
        $applied += [int]$invCounts.Applied
        $failed += [int]$invCounts.Failed
    }

    if ($applied -eq 0 -and $failed -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "$TweakKey icin uygulanacak bildirimsel islem bulunamadi."
        return $false
    }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey tamamlanamadi: $failed islem basarisiz, $applied islem tamam."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "$TweakKey tamamlandi ($applied islem)."
    return $true
    } finally {
        if ($null -ne $localTx) {
            try {
                $null = Complete-KaanRevertTransaction -Transaction $localTx
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Backup" -Message "Anlik geri alma yedegi yazilamadi ($TweakKey): $($_.Exception.Message)"
            }
        }
    }
}
