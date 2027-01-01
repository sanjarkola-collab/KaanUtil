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
    if ($null -eq $sync -or $null -eq $sync.configs) { return $null }

    if ($TweakKey.StartsWith('_', [System.StringComparison]::Ordinal)) { return $null }
    foreach ($cfgName in @('crysistweaks', 'crysisconfig')) {
        $config = $sync.configs.$cfgName
        if ($null -eq $config) { continue }
        $property = $config.PSObject.Properties[$TweakKey]
        if ($property) { return $property.Value }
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

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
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
    $hasActiveTx = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) -or ($null -ne $script:KaanActiveRevertTx)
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
                & ([scriptblock]::Create($s))
                Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Betik adimi tamamlandi ($TweakKey / $StepProperty)."
                $stepApplied++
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
            if ($literalPath -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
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
                    $hiveMatch = [regex]::Match($literalPath, '^(?:Microsoft\.PowerShell\.Core\\Registry::)?(?:(?<hive>HKLM|HKCU):\\|HKEY_USERS\\(?<sid>S-1-5-[0-9-]+)\\)(?<subKey>.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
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
            if ($null -eq (Get-Service -Name ([string]$item.Name) -ErrorAction SilentlyContinue)) { continue }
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
