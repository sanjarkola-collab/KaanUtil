function Invoke-WPFAppxInstall {
    if (Get-Command -Name 'Test-KaanDryRunBlocked' -ErrorAction SilentlyContinue) {
        if (Test-KaanDryRunBlocked -Action 'AppX Install') { return }
    } elseif ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true) {
        Write-WinUtilLog -Level "INFO" -Component "AppX" -Message "[DryRun] AppX kurulumu atlandi."
        return
    }
    if ((Get-Command -Name 'Test-WinUtilOfflineBlocked' -ErrorAction SilentlyContinue) -and (Test-WinUtilOfflineBlocked -Feature 'AppX Install')) {
        return
    }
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
            $key = $Selected[$index]
            if ($null -eq $Apps -or -not ($Apps -is [System.Collections.IDictionary]) -or -not $Apps.Contains($key) -or $null -eq $Apps[$key]) {
                Write-WinUtilLog -Level "WARN" -Component "AppX" -Message "Tanimsiz AppX anahtari atlandi: $key"
                continue
            }
            $app = $Apps[$key]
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
