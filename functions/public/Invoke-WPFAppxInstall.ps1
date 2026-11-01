function Invoke-WPFAppxInstall {
    if ($null -eq $sync.selectedAppx -or $sync.selectedAppx.Count -eq 0) {
        Show-WinUtilMessage -Message "AppX paketi secilmedi." -Title "KaanUtil - AppX" -Button "OK" -Icon "Warning"
        return
    }

    Start-WinUtilJob -Name "AppX install" -Description "Installing AppX packages" -Parameters @{
        Selected = @($sync.selectedAppx)
        Apps = $sync.configs.appxHashtable
    } -ScriptBlock {
        param($Selected, $Apps)

        $totalPackages = @($Selected).Count
        $results = [System.Collections.Generic.List[object]]::new()
        Write-WinUtilLog -Component "AppX" -Message "Starting AppX install for $totalPackages selected package(s)."

        for ($index = 0; $index -lt $totalPackages; $index++) {
            $app = $Apps[$Selected[$index]]
            $position = $index + 1

            Step-WinUtilJob -Status "Installing $($app.Content) ($position/$totalPackages)" -Percent ([int](($index / $totalPackages) * 100))
            Write-Host "Installing $($app.Content)"
            $appResults = @(Install-WinUtilAPPX -Name $app.PackageId -StoreId $app.StoreId)
            $results.AddRange([object[]]$appResults)
            $hasFailed = $false
            $hasSkipped = $false
            foreach ($r in $appResults) {
                if ($r.Outcome -eq "Failed") { $hasFailed = $true; break }
                if ($r.Outcome -eq "Skipped") { $hasSkipped = $true }
            }
            $status = if ($hasFailed) { "Failed" } elseif ($hasSkipped) { "Skipped" } else { "Installed" }
            Step-WinUtilJob -Status "$status $($app.Content) ($position/$totalPackages)" -Percent ([int](($position / $totalPackages) * 100))
        }

        Complete-WinUtilPackageRun -Action "Install" -Results $results
    }
}
