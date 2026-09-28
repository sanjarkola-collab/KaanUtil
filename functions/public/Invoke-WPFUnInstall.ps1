function Invoke-WPFUnInstall {
    param(
        [Parameter(Mandatory=$false)]
        [PSObject[]]$PackagesToUninstall = $($sync.selectedApps | Foreach-Object { $sync.configs.applicationsHashtable.$_ })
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
    if (Test-KaanDryRunBlocked -Action "Uninstall" -Detail ("kaldirilacak uygulamalar: " + (@($PackagesToUninstall | ForEach-Object { $_.Name }) -join ", "))) {
        return
    }

    $ButtonType = "YesNo"
    $MessageboxTitle = "KaanUtil - Emin misiniz?"
    $Messageboxbody = ("Su uygulamalar kaldirilacak: `n $($PackagesToUninstall | Select-Object Name, Description| Out-String)")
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
            New-Item -Path "$Env:SystemRoot\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe\MicrosoftEdge.exe" -Force | Out-Null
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
