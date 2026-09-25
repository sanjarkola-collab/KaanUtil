function Invoke-WPFFeatureInstall {
    <#

    .SYNOPSIS
        Installs selected Windows Features

    .PARAMETER DryRun
        Lists the selected features and installs nothing. $sync.DryRun has the same effect.

    #>
    param([switch]$DryRun)

    if ($null -eq $sync.selectedFeatures -or $sync.selectedFeatures.Count -eq 0) {
        Show-WinUtilMessage -Message "Kurulacak Windows ozelligi secilmedi." -Title "KaanUtil - Ozellikler" -Button "OK" -Icon "Warning"
        return
    }

    if ($DryRun -or $sync.DryRun -eq $true) {
        Write-WinUtilLog -Component "Features" -Message "[DryRun] Kurulacak Windows ozellikleri (kurulmadi): $(@($sync.selectedFeatures) -join ', ')"
        return
    }

    Start-WinUtilJob -Name "Features" -Description "Installing Windows features" -Parameters @{
        Features = @($sync.selectedFeatures)
    } -ScriptBlock {
        param($Features)

        $total = @($Features).Count
        $completed = 0

        foreach ($feature in $Features) {
            $completed++
            Step-WinUtilJob -Status "Installing $feature ($completed/$total)" -Percent ([int]((($completed - 1) / $total) * 100))
            Measure-WinUtilStep -Scope "Features" -Name $feature -ScriptBlock {
                Invoke-WinUtilFeatureInstall $feature
            }
            Step-WinUtilJob -Status "Installed $feature ($completed/$total)" -Percent ([int](($completed / $total) * 100))
        }

        Write-Host "A reboot may be required."
    }
}
