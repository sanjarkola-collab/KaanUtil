function Invoke-WPFUnInstall {
    param(
        [Parameter(Mandatory=$false)]
        [PSObject[]]$PackagesToUninstall = @($sync.selectedApps | ForEach-Object { $sync.configs.applicationsHashtable.$_ } | Where-Object { $null -ne $_ })
    )
    <#

    .SYNOPSIS
        Uninstalls the selected programs
    #>

    if ($PackagesToUninstall.Count -eq 0) {
        $WarningMsg = "Kaldirilacak programlari secin."
        Show-WinUtilMessage -Message $WarningMsg -Title "KaanUtil - Kaldir" -Button "OK" -Icon "Warning"
        return
    }

    # The per-app popup calls this directly, past the Invoke-WPFButton DryRun plan
    $dryRunPkgNames = @($PackagesToUninstall | ForEach-Object {
        if ($_.content) { $_.content } elseif ($_.Content) { $_.Content } elseif ($_.Name) { $_.Name } else { $_.winget }
    })
    if (Test-KaanDryRunBlocked -Action "Uninstall" -Detail ("kaldirilacak uygulamalar: " + ($dryRunPkgNames -join ", "))) {
        return
    }

    $ButtonType = "YesNo"
    $MessageboxTitle = "KaanUtil - Emin misiniz?"
    $pkgLines = @($PackagesToUninstall | ForEach-Object {
        $label = if ($_.content) { $_.content } elseif ($_.Content) { $_.Content } elseif ($_.Name) { $_.Name } else { "Bilinmeyen Uygulama" }
        $pkgId = if ($_.winget -and $_.winget -ne "na") { $_.winget } elseif ($_.choco -and $_.choco -ne "na") { $_.choco } elseif ($_.scoop -and $_.scoop -ne "na") { $_.scoop } else { "" }
        if ($pkgId) { "• $label ($pkgId)" } else { "• $label" }
    })
    $Messageboxbody = "Su uygulamalar kaldirilacak:`n`n" + ($pkgLines -join "`n")
    $MessageIcon = "Information"

    $confirm = Show-WinUtilMessage -Message $Messageboxbody -Title $MessageboxTitle -Button $ButtonType -Icon $MessageIcon

    if ($confirm -ne "Yes") { return }

    $ManagerPreference = $sync.preferences.packagemanager
    Write-WinUtilLog -Component "Uninstall" -Message "Uninstall requested for $(@($PackagesToUninstall).Count) selected package(s) using preference: $ManagerPreference"
    $packageSummary = Get-WinUtilPackageLogSummary -Packages $PackagesToUninstall -Preference $ManagerPreference
    Write-WinUtilLog -Component "Uninstall" -Message "Uninstall selected package(s): $($packageSummary -join '; ')"

    Start-WinUtilJob -Name "Uninstall" -Description "Uninstalling apps" -DisableAppList -Parameters @{
        PackagesToUninstall = $PackagesToUninstall
        ManagerPreference = $ManagerPreference
    } -ScriptBlock {
        param($PackagesToUninstall, $ManagerPreference)

        $packagesSorted = Get-WinUtilSelectedPackages -PackageList $PackagesToUninstall -Preference $ManagerPreference
        $packagesWinget = $packagesSorted['Winget']
        $packagesChoco = $packagesSorted['Choco']
        $packagesScoop = $packagesSorted['Scoop']
        # A manager with no list counts as zero; @($null).Count is 1, which inflated every step
        $totalPackages = 0
        foreach ($managerList in @($packagesWinget, $packagesChoco, $packagesScoop)) {
            if ($null -ne $managerList) { $totalPackages += @($managerList).Count }
        }
        $completedPackages = 0
        Write-WinUtilLog -Component "Uninstall" -Message "Uninstall package manager split: winget=$(@($packagesWinget).Count), choco=$(@($packagesChoco).Count), scoop=$(@($packagesScoop).Count)"

        if ($packagesWinget -contains "Microsoft.Edge") {
            try {
                New-Item -Path "$Env:SystemRoot\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe\MicrosoftEdge.exe" -Force -ErrorAction SilentlyContinue | Out-Null
            } catch {
                Write-WinUtilLog -Level "DEBUG" -Component "Uninstall" -Message "Edge dummy dosya olusturulamadi (TrustedInstaller): $($_.Exception.Message)"
            }
        }

        $results = @()

        if ($packagesWinget.Count -gt 0) {
            foreach ($program in $packagesWinget) {
                $position = $completedPackages + 1
                Step-WinUtilJob -Status "Uninstalling $program ($position/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))

                $results += Measure-WinUtilStep -Scope "Uninstall" -Name "winget $program" -ScriptBlock {
                    Install-WinUtilProgramWinget -Action Uninstall -Programs @($program)
                }
                $completedPackages++
                Step-WinUtilJob -Status "Uninstalled $program ($completedPackages/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))
            }
        }

        if ($packagesChoco.Count -gt 0) {
            $position = $completedPackages + 1
            Step-WinUtilJob -Status "Uninstalling Chocolatey packages ($position/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))

            $chocoBase = [int](($completedPackages / $totalPackages) * 100)
            $chocoSpan = [int]((@($packagesChoco).Count / $totalPackages) * 100)
            $results += Measure-WinUtilStep -Scope "Uninstall" -Name "choco $($packagesChoco -join ', ')" -ScriptBlock {
                Install-WinUtilProgramChoco -Action Uninstall -Programs $packagesChoco -ProgressBase $chocoBase -ProgressSpan $chocoSpan
            }
            $completedPackages += @($packagesChoco).Count
            Step-WinUtilJob -Status "Uninstalled Chocolatey packages ($completedPackages/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))
        }

        if ($packagesScoop.Count -gt 0) {
            $position = $completedPackages + 1
            Step-WinUtilJob -Status "Uninstalling Scoop packages ($position/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))

            $scoopBase = [int](($completedPackages / $totalPackages) * 100)
            $scoopSpan = [int]((@($packagesScoop).Count / $totalPackages) * 100)
            $results += Measure-WinUtilStep -Scope "Uninstall" -Name "scoop $($packagesScoop -join ', ')" -ScriptBlock {
                Install-WinUtilProgramScoop -Action Uninstall -Programs $packagesScoop -ProgressBase $scoopBase -ProgressSpan $scoopSpan
            }
            $completedPackages += @($packagesScoop).Count
            Step-WinUtilJob -Status "Uninstalled Scoop packages ($completedPackages/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))
        }

        Complete-WinUtilPackageRun -Action "Uninstall" -Results $results
    }
}
