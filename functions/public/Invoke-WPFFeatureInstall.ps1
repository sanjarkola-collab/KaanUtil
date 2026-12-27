function Invoke-WPFFeatureInstall {
    <#

    .SYNOPSIS
        Installs or uninstalls selected Windows Features

    .PARAMETER Undo
        If specified, uninstalls or reverses the selected features.

    .PARAMETER DryRun
        Lists the selected features and installs or uninstalls nothing. $sync.DryRun has the same effect.

    #>
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }

    $rawFeatures = if ($null -eq $syncRef) {
        $null
    } elseif ($syncRef -is [System.Collections.IDictionary]) {
        $syncRef['selectedFeatures']
    } elseif ($null -ne $syncRef.PSObject.Properties['selectedFeatures']) {
        $syncRef.selectedFeatures
    } else {
        $null
    }
    $selectedFeatures = @(if ($null -ne $rawFeatures) { $rawFeatures } else { @() })

    if ($selectedFeatures.Count -eq 0) {
        $msg = if ($Undo) { "Kaldirilacak Windows ozelligi secilmedi." } else { "Kurulacak Windows ozelligi secilmedi." }
        Show-WinUtilMessage -Message $msg -Title "KaanUtil - Ozellikler" -Button "OK" -Icon "Warning"
        return
    }

    $syncDryRun = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['DryRun'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['DryRun']) { $syncRef.DryRun } else { $null }
    if ($DryRun -or $syncDryRun -eq $true) {
        $actionLog = if ($Undo) { "kaldirilacak Windows ozellikleri (kaldirilmadi)" } else { "Kurulacak Windows ozellikleri (kurulmadi)" }
        Write-WinUtilLog -Component "Features" -Message "[DryRun] $actionLog`: $($selectedFeatures -join ', ')"
        return
    }

    $jobDesc = if ($Undo) { "Uninstalling Windows features" } else { "Installing Windows features" }
    Start-WinUtilJob -Name "Features" -Description $jobDesc -Parameters @{
        Features = $selectedFeatures
        Undo     = [bool]$Undo
    } -ScriptBlock {
        param($Features, $Undo)

        $total = @($Features).Count
        $completed = 0

        $actionName = if ($Undo) { "Uninstalling" } else { "Installing" }
        $doneName   = if ($Undo) { "Uninstalled" } else { "Installed" }

        foreach ($feature in $Features) {
            $completed++
            Step-WinUtilJob -Status "$actionName $feature ($completed/$total)" -Percent ([int]((($completed - 1) / $total) * 100))
            Measure-WinUtilStep -Scope "Features" -Name $feature -ScriptBlock {
                Invoke-WinUtilFeatureInstall -CheckBox $feature -Undo:$Undo
            }
            Step-WinUtilJob -Status "$doneName $feature ($completed/$total)" -Percent ([int](($completed / $total) * 100))
        }

        Write-Host "A reboot may be required."
    }
}
