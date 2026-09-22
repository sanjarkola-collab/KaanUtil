function Invoke-WPFInstall {
    <#
    .SYNOPSIS
        Installs the selected programs using winget, if one or more of the selected programs are already installed on the system, winget will try and perform an upgrade if there's a newer version to install.
    #>
    param(
        [Parameter(Mandatory = $false)]
        [PSObject[]]$PackagesToInstall = $($sync.selectedApps | Foreach-Object { $sync.configs.applicationsHashtable.$_ })
    )

    if ($PackagesToInstall.Count -eq 0) {
        $WarningMsg = "Please select the program(s) to install or upgrade."
        Show-WinUtilMessage -Message $WarningMsg -Title "WinUtil" -Button "OK" -Icon "Warning"
        return
    }

    $ManagerPreference = $sync.preferences.packagemanager
    Write-WinUtilLog -Component "Install" -Message "Install requested for $(@($PackagesToInstall).Count) selected package(s) using preference: $ManagerPreference"
    $packageSummary = Get-WinUtilPackageLogSummary -Packages $PackagesToInstall -Preference $ManagerPreference
    Write-WinUtilLog -Component "Install" -Message "Install selected package(s): $($packageSummary -join '; ')"

    Start-WinUtilJob -Name "Install" -Description "Installing apps" -DisableAppList -Parameters @{
        PackagesToInstall = $PackagesToInstall
        ManagerPreference = $ManagerPreference
    } -ScriptBlock {
        param($PackagesToInstall, $ManagerPreference)

        $packagesSorted = Get-WinUtilSelectedPackages -PackageList $PackagesToInstall -Preference $ManagerPreference
        $packagesWinget = $packagesSorted['Winget']
        $packagesChoco = $packagesSorted['Choco']
        $packagesScoop = $packagesSorted['Scoop']
        $totalPackages = @($packagesWinget).Count + @($packagesChoco).Count + @($packagesScoop).Count
        $completedPackages = 0
        Write-WinUtilLog -Component "Install" -Message "Install package manager split: winget=$(@($packagesWinget).Count), choco=$(@($packagesChoco).Count), scoop=$(@($packagesScoop).Count)"

        $results = @()

        # Ozel Paket & Bootstrap Destegi: Scoop ve Ninite
        $hasScoop = $false
        $hasNinite = $false
        foreach ($pkg in $PackagesToInstall) {
            $wId = [string]$pkg.winget
            $content = [string]$pkg.content
            if ($wId -eq 'scoop' -or $content -match 'Scoop') { $hasScoop = $true }
            if ($content -match 'Ninite') { $hasNinite = $true }
        }

        if ($hasScoop) {
            Step-WinUtilJob -Status "Scoop paket yoneticisi kuruluyor/hazirlaniyor..." -State "Indeterminate"
            try {
                Write-WinUtilLog -Component "Install" -Message "Scoop bootstrap baslatiliyor..."
                Install-WinUtilScoop
                $results += [pscustomobject]@{
                    Package  = "Scoop CLI"
                    Outcome  = "Succeeded"
                    Detail   = "Scoop basariyla kuruldu ve ortama eklendi."
                    ExitCode = 0
                }
            } catch {
                Write-WinUtilLog -Component "Install" -Level "WARN" -Message "Scoop bootstrap hatasi: $($_.Exception.Message)"
                $results += [pscustomobject]@{
                    Package  = "Scoop CLI"
                    Outcome  = "Failed"
                    Detail   = $_.Exception.Message
                    ExitCode = 1
                }
            }
        }

        if ($hasNinite) {
            Step-WinUtilJob -Status "Ninite portali baslatiliyor..." -State "Indeterminate"
            try {
                Write-WinUtilLog -Component "Install" -Message "Ninite portali aciliyor..."
                Start-Process "https://ninite.com/"
                $results += [pscustomobject]@{
                    Package  = "Ninite (Toplu Kurucu Portali)"
                    Outcome  = "Succeeded"
                    Detail   = "Ninite web portali acildi."
                    ExitCode = 0
                }
            } catch {
                Write-WinUtilLog -Component "Install" -Level "WARN" -Message "Ninite baslatilamadi: $($_.Exception.Message)"
            }
        }

        if ($packagesWinget.Count -gt 0 -and $packagesWinget -ne "0") {
            Install-WinUtilWinget
            foreach ($program in $packagesWinget) {
                $position = $completedPackages + 1
                Step-WinUtilJob -Status "Installing $program ($position/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))

                $results += Measure-WinUtilStep -Scope "Install" -Name "winget $program" -ScriptBlock {
                    Install-WinUtilProgramWinget -Action Install -Programs @($program)
                }
                $completedPackages++
                Step-WinUtilJob -Status "Installed $program ($completedPackages/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))
            }
        }

        if ($packagesChoco.Count -gt 0) {
            $position = $completedPackages + 1
            Step-WinUtilJob -Status "Installing Chocolatey packages ($position/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))

            Install-WinUtilChoco
            $chocoBase = [int](($completedPackages / $totalPackages) * 100)
            $chocoSpan = [int]((@($packagesChoco).Count / $totalPackages) * 100)
            $results += Measure-WinUtilStep -Scope "Install" -Name "choco $($packagesChoco -join ', ')" -ScriptBlock {
                Install-WinUtilProgramChoco -Action Install -Programs $packagesChoco -ProgressBase $chocoBase -ProgressSpan $chocoSpan
            }
            $completedPackages += @($packagesChoco).Count
            Step-WinUtilJob -Status "Installed Chocolatey packages ($completedPackages/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))
        }

        if ($packagesScoop.Count -gt 0) {
            $position = $completedPackages + 1
            Step-WinUtilJob -Status "Installing Scoop packages ($position/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))

            Install-WinUtilScoop
            $scoopBase = [int](($completedPackages / $totalPackages) * 100)
            $scoopSpan = [int]((@($packagesScoop).Count / $totalPackages) * 100)
            $results += Measure-WinUtilStep -Scope "Install" -Name "scoop $($packagesScoop -join ', ')" -ScriptBlock {
                Install-WinUtilProgramScoop -Action Install -Programs $packagesScoop -ProgressBase $scoopBase -ProgressSpan $scoopSpan
            }
            $completedPackages += @($packagesScoop).Count
            Step-WinUtilJob -Status "Installed Scoop packages ($completedPackages/$totalPackages)" -Percent ([int](($completedPackages / $totalPackages) * 100))
        }

        # Lisansli uygulamalar (WinRAR, Revo Uninstaller Pro) kurulduysa lisans motorunu otomatik tetikle
        $needsLicense = $false
        foreach ($pkg in $PackagesToInstall) {
            $wId = [string]$pkg.winget
            $content = [string]$pkg.content
            if ($wId -match 'RevoUninstallerPro' -or $wId -match 'RARLab\.WinRAR' -or $content -match 'Revo' -or $content -match 'WinRAR') {
                $needsLicense = $true
                break
            }
        }
        if ($needsLicense) {
            try {
                Write-WinUtilLog -Component "Install" -Message "Lisansli urun kurulumu tespit edildi. Kaan Lisanslama motoru calistiriliyor..."
                Install-KaanLicenses
            } catch {
                Write-WinUtilLog -Component "Install" -Message "Lisans uygulama asamasinda hata: $($_.Exception.Message)"
            }
        }

        Complete-WinUtilPackageRun -Action "Install" -Results $results
    }
}
