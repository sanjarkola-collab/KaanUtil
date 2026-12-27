function Set-KaanUltimatePowerPlan {
    <#
    .SYNOPSIS
        Windows "Nihai Performans" (Ultimate Performance) guc planini etkinlestirir; -Undo onceki plana doner.
    .DESCRIPTION
        Plan degistirilmeden ONCE eski aktif planin GUID'i power-plan.json'a yazilir (ilk
        degisiklik kazanir: tekrar calistirma kaydin uzerine yazmaz). Kayit yazilamazsa plan
        DEGISTIRILMEZ. Var olan bir Nihai Performans plani yeniden kullanilir; yoksa gizli
        sablondan bir kopya olusturulur ve kopyanin GUID'i de kaydedilir, boylece geri alma
        yalniz KaanUtil'in olusturdugu plani siler. Eski surum her calismada yeni bir kopya
        olusturuyordu ve Guc Secenekleri'nde ayni adli planlar birikiyordu.
    .PARAMETER Undo
        Restore-KaanPowerPlan ile onceki aktif plana doner.
    .PARAMETER StatePath
        Onceki plan kaydi (varsayilan: %ProgramData%\KaanToolbox\state\power-plan.json).
    .PARAMETER DryRun
        Sistemi degistirmeden yapilacaklari bildirir.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Undo,
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\power-plan.json",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($Undo) {
        return (Restore-KaanPowerPlan -StatePath $StatePath -DryRun:$isDryRun)
    }

    if (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) {
        $ultEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks -and $sync.configs.tweaks.PSObject.Properties['WPFAddUltPerf']) {
            $sync.configs.tweaks.WPFAddUltPerf
        } else {
            [pscustomobject]@{ RequiredChassis = @('Desktop'); ExcludedCpuTraits = @('AmdX3dDualCcd') }
        }
        $compat = Test-KaanTweakOsCompatibility -TweakEntry $ultEntry -TweakKey 'WPFAddUltPerf'
        if ($null -ne $compat -and ($compat.IsConditionBlocked -eq $true -or $compat.IsCompatible -eq $false)) {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "Nihai Performans guc plani engellendi: $($compat.Reason)"
            return $false
        }
    }

    Write-Host "`n[POWER] Nihai Performans (Ultimate Performance) guc plani ayarlaniyor..." -ForegroundColor Cyan
    if ($isDryRun) {
        Write-Host " [DryRun] Onceki plan kaydedilip Ultimate Performance guc plani etkinlestirilecek." -ForegroundColor Yellow
        return $true
    }

    $guidPattern = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
    try {
        $activeMatch = [regex]::Match((powercfg /getactivescheme 2>&1 | Out-String), $guidPattern)
        if (-not $activeMatch.Success) {
            Write-Host "[POWER] Aktif guc plani okunamadi; plan degistirilmedi." -ForegroundColor DarkYellow
            return $false
        }
        $previousGuid = $activeMatch.Value

        # An existing Ultimate Performance plan is reused. The alternation sits in its own group:
        # '(GUID)\s+\(Nihai Performans|Ultimate Performance\)' split the whole pattern in two and
        # left Groups[1] empty, so 'powercfg -setactive ""' ran and success was still printed.
        $targetGuid = $null
        $createdGuid = $null
        $schemeList = (powercfg /list 2>&1 | Out-String)
        # The copy an earlier run made comes first: it is found by GUID, so a renamed plan or a
        # Windows language other than Turkish/English does not get a new copy on every run
        $recordedCopy = $null
        if ((Test-Path -LiteralPath $StatePath -PathType Leaf) -and (Test-KaanTrustedStateFile -Path $StatePath)) {
            try { $recordedCopy = [string](Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop).CreatedSchemeGuid } catch { $recordedCopy = $null }
        }
        $existingMatch = [regex]::Match($schemeList, "($guidPattern)\s+\((?:Nihai Performans|Ultimate Performance)\)")
        if ($recordedCopy -match "^$guidPattern$" -and $schemeList -match [regex]::Escape($recordedCopy)) {
            $targetGuid = $recordedCopy
        } elseif ($existingMatch.Success) {
            $targetGuid = $existingMatch.Groups[1].Value
        } else {
            $duplicateMatch = [regex]::Match((powercfg /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1 | Out-String), $guidPattern)
            if ($duplicateMatch.Success) {
                $targetGuid = $duplicateMatch.Value
                $createdGuid = $targetGuid
            }
        }
        if ([string]::IsNullOrWhiteSpace($targetGuid)) {
            Write-Host "[POWER] Guc plani olusturulamadi veya desteklenmiyor." -ForegroundColor DarkYellow
            return $false
        }
        if ([string]::Equals($previousGuid, $targetGuid, [StringComparison]::OrdinalIgnoreCase)) {
            Write-Host "[POWER] [OK] Nihai Performans guc plani zaten aktif (GUID: $targetGuid)" -ForegroundColor Green
            return $true
        }

        # The undo record is written before anything changes; without it the plan is not switched
        if (-not (Save-KaanPowerPlanState -StatePath $StatePath -PreviousGuid $previousGuid -CreatedGuid $createdGuid -SchemeList $schemeList)) {
            if ($createdGuid) { $null = powercfg /delete $createdGuid 2>&1 }
            Write-Host "[POWER] Onceki plan kaydedilemedigi icin guc plani degistirilmedi." -ForegroundColor DarkYellow
            return $false
        }

        $null = powercfg /setactive $targetGuid 2>&1
        # An empty or invalid GUID can fail silently: the result is checked
        $active = (powercfg /getactivescheme 2>&1 | Out-String)
        if ($active -match [regex]::Escape($targetGuid)) {
            Write-Host "[POWER] [OK] Nihai Performans guc plani aktif edildi (GUID: $targetGuid)" -ForegroundColor Green
            return $true
        }
        Write-Host "[POWER] Guc plani aktif edilemedi (GUID: $targetGuid)." -ForegroundColor DarkYellow
        return $false
    } catch {
        Write-Host "[POWER] Hata: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Save-KaanPowerPlanState {
    <#
    .SYNOPSIS
        Set-KaanUltimatePowerPlan'in geri alma kaydini yazar; var olan kaydin onceki planini korur.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$StatePath,
        [Parameter(Mandatory)][string]$PreviousGuid,
        [AllowNull()][AllowEmptyString()][string]$CreatedGuid,
        # 'powercfg /list' output: a recorded plan that is no longer there cannot be restored
        [AllowNull()][AllowEmptyString()][string]$SchemeList
    )

    try {
        # The state directory is shared with other undo records and replayed with admin rights
        if (-not (Set-KaanSecureDirectory -Path (Split-Path -Parent $StatePath) -Component "Power")) { return $false }

        $record = [ordered]@{ Version = 1; PreviousSchemeGuid = $PreviousGuid; CreatedSchemeGuid = $CreatedGuid; SavedAt = (Get-Date).ToString("o") }
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            # The first change wins: a repeat run keeps the plan that was active before KaanUtil
            if (-not (Test-KaanTrustedStateFile -Path $StatePath)) { return $false }
            $existing = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ([string]::IsNullOrWhiteSpace([string]$existing.PreviousSchemeGuid)) { return $false }
            $storedPrevious = [string]$existing.PreviousSchemeGuid
            $storedCreated = [string]$existing.CreatedSchemeGuid
            # A plan the record names but Windows no longer has (powercfg /restoredefaultschemes
            # deletes custom plans) would make the undo fail forever: the record starts over
            if ([string]::IsNullOrWhiteSpace($SchemeList) -or $SchemeList -match [regex]::Escape($storedPrevious)) {
                $record.PreviousSchemeGuid = $storedPrevious
                $record.SavedAt = [string]$existing.SavedAt
            } else {
                Write-KaanUiLog -Level "WARN" -Component "Power" -Message "Kayittaki onceki guc plani artik yok ($storedPrevious); kayit yenilendi."
            }
            if (-not [string]::IsNullOrWhiteSpace($storedCreated) -and ([string]::IsNullOrWhiteSpace($SchemeList) -or $SchemeList -match [regex]::Escape($storedCreated))) {
                $record.CreatedSchemeGuid = $storedCreated
            }
        }
        [IO.File]::WriteAllText($StatePath, ($record | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Guc plani geri alma kaydi yazilamadi: $($_.Exception.Message)"
        return $false
    }
}
