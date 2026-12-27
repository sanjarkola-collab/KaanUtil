function Set-KaanComboTweakState {
    <#
    .SYNOPSIS
        Applies one state of a registry-backed tweaks.json combobox, honouring DryRun.
    .DESCRIPTION
        Uses the combobox engine (Set-WinUtilRegistryComboState, which verifies the write and
        rolls back on failure). Invoke-KaanTweak and Undo-KaanTweak use it for keys that were
        merged into a combobox (WPFTweaksDisableMpo, WPFTweaksIPv46); the GUI combobox can use it
        so a selection honours DryRun as well.
    .OUTPUTS
        [bool] $true when the state was applied (or, in DryRun, would be).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        [string]$TweakKey,

        [Parameter(Mandatory)]
        [string]$State,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $entry = $null
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) {
        $property = $sync.configs.tweaks.PSObject.Properties[$TweakKey]
        if ($null -ne $property) { $entry = $property.Value }
    }
    if ($null -eq $entry -or -not [string]::Equals([string]$entry.Type, "Combobox", [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey bir kayit defteri acilir listesi degil."
        return $false
    }

    $registry = @($entry.registry | Where-Object { $null -ne $_ -and $null -ne $_.Values })
    if ($registry.Count -eq 0 -or $null -eq $registry[0].Values.PSObject.Properties[$State]) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey icin gecersiz durum: '$State'."
        return $false
    }

    if ($isDryRun) {
        foreach ($setting in $registry) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] $TweakKey = '$State': $($setting.Path)\$($setting.Name) -> $($setting.Values.PSObject.Properties[$State].Value)"
        }
        return $true
    }

    try {
        Set-WinUtilRegistryComboState -Registry $registry -State $State
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey = '$State' uygulanamadi: $($_.Exception.Message)"
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "$TweakKey = '$State' uygulandi."
    return $true
}
