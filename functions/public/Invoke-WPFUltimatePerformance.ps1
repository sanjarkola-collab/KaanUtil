function Invoke-WPFUltimatePerformance ([switch]$Enable) {
    <#

    .SYNOPSIS
        Activates the Ultimate Performance power plan, or goes back to the plan that was active before

    .DESCRIPTION
        Both buttons go through Set-KaanUltimatePowerPlan. It records the previously active plan
        before switching (first record wins), reuses an existing Ultimate Performance plan
        instead of adding a copy per click, and its -Undo activates the recorded plan and deletes
        only the copy KaanUtil made.

        The disable button used to run "powercfg /restoredefaultschemes": that deletes every
        custom and OEM plan (a vendor's Ryzen Balanced, for example), resets edits to the
        built-in ones and does not switch back to the previous plan.

        Set-KaanUltimatePowerPlan reports failure as $false; the job layer needs an exception.

    #>

    if ($Enable) {
        if (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) {
            $ultEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks -and $sync.configs.tweaks.PSObject.Properties['WPFAddUltPerf']) {
                $sync.configs.tweaks.WPFAddUltPerf
            } else {
                [pscustomobject]@{ RequiredChassis = @('Desktop'); ExcludedCpuTraits = @('AmdX3dDualCcd') }
            }
            $compat = Test-KaanTweakOsCompatibility -TweakEntry $ultEntry -TweakKey 'WPFAddUltPerf'
            if ($null -ne $compat -and ($compat.IsConditionBlocked -eq $true -or $compat.IsCompatible -eq $false)) {
                Write-WinUtilLog -Level "WARN" -Component "Power" -Message "Ultimate Performance blocked: $($compat.Reason)"
                return
            }
        }
        Step-WinUtilJob -Status "Adding the Ultimate Performance power plan" -State "Indeterminate"
        Write-WinUtilLog -Component "Power" -Message "Activating the Ultimate Performance power plan."
        if (-not (Set-KaanUltimatePowerPlan)) {
            throw "The Ultimate Performance power plan could not be activated; see the log."
        }
        Write-WinUtilLog -Component "Power" -Message "Ultimate Performance power plan activated."
    } else {
        Step-WinUtilJob -Status "Restoring the previous power plan" -State "Indeterminate"
        Write-WinUtilLog -Component "Power" -Message "Restoring the power plan that was active before Ultimate Performance."
        if (-not (Set-KaanUltimatePowerPlan -Undo)) {
            throw "The previous power plan could not be restored; see the log."
        }
        Write-WinUtilLog -Component "Power" -Message "Previous power plan restored."
    }
}
