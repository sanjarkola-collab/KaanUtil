function Set-KaanWin32PrioritySeparation {
    <#
    .SYNOPSIS
        Win32PrioritySeparation zamanlayici degerini guvenli ve geri alinabilir sekilde ayarlar.
    .DESCRIPTION
        Secenekler (Microsoft belgeli PriorityControl):
          - Default        (0x02 / 2)  : Windows istemci varsayilani
          - BalancedGaming (0x26 / 38) : Kisa, degisken, 3x on plan artisi (AtlasOS / Win11 onerilen)
          - ShortFixed     (0x2A / 42) : Kisa, sabit kuantum, 3x on plan artisi (dusuk gecikme testi)
        Onceki deger Set-KaanPolicyBundle ile yedeklenir; -Undo orijinaline doner.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [ValidateSet('Default', 'BalancedGaming', 'ShortFixed')]
        [string]$Mode = 'BalancedGaming',
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
    $name = 'Win32PrioritySeparation'

    if ($Undo) {
        if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("$path\$name", 'Win32PrioritySeparation geri al')) { return $false }
        return [bool](Restore-KaanPolicyBundle -BundleName 'Win32PrioritySeparation' -Component 'Scheduler' -DryRun:$isDryRun -Defaults @(
            @{ Path = $path; Name = $name; Type = 'DWord'; Value = 2 }
        ))
    }

    $value = switch ($Mode) {
        'Default'        { 2 }
        'BalancedGaming' { 38 }
        'ShortFixed'     { 42 }
    }
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("$path\$name = $value", "Win32PrioritySeparation ($Mode) uygula")) { return $false }
    Write-KaanUiLog -Level 'INFO' -Component 'Scheduler' -Message ("Win32PrioritySeparation -> {0} (0x{0:X2}, {1})" -f $value, $Mode)
    return [bool](Set-KaanPolicyBundle -BundleName 'Win32PrioritySeparation' -Component 'Scheduler' -DryRun:$isDryRun -Values @(
        @{ Path = $path; Name = $name; Type = 'DWord'; Value = $value }
    ))
}
