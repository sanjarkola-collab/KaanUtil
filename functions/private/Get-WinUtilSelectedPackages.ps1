function Get-WinUtilSelectedPackages {

     [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
     param(
         [Parameter(Mandatory = $true)]
         [object] $PackageList,

         [Parameter(Mandatory = $true)]
         [string] $Preference
     )

    # A single package has no meaningful percentage to show
    if ($PackageList.count -eq 1) {
        Step-WinUtilJob -State "Indeterminate"
    }

    $packagesWinget = [System.Collections.ArrayList]::new()
    $packagesChoco = [System.Collections.ArrayList]::new()
    $packagesScoop = [System.Collections.ArrayList]::new()
    $packages = @{
        Winget = $packagesWinget
        Choco = $packagesChoco
        Scoop = $packagesScoop
    }

    function Add-WinUtilPackageId {
        param(
            [System.Collections.ArrayList]$Target,
            $PackageId
        )

        if ([string]::IsNullOrWhiteSpace([string]$PackageId) -or $PackageId -eq "na") {
            return
        }

        if (-not $Target.Contains($PackageId)) {
            $null = $Target.Add($PackageId)
        }
    }

    foreach ($package in $PackageList) {
        switch ($Preference) {
            "Choco" {
                if ([string]::IsNullOrWhiteSpace([string]$package.choco) -or $package.choco -eq "na") {
                    Add-WinUtilPackageId -Target $packagesWinget -PackageId $package.winget
                } else {
                    Add-WinUtilPackageId -Target $packagesChoco -PackageId $package.choco
                }
            }
            "Scoop" {
                if (-not [string]::IsNullOrWhiteSpace([string]$package.scoop) -and $package.scoop -ne "na") {
                    Add-WinUtilPackageId -Target $packagesScoop -PackageId $package.scoop
                } elseif (-not [string]::IsNullOrWhiteSpace([string]$package.choco) -and $package.choco -ne "na") {
                    Add-WinUtilPackageId -Target $packagesChoco -PackageId $package.choco
                } else {
                    Add-WinUtilPackageId -Target $packagesWinget -PackageId $package.winget
                }
            }
            "Winget" {
                Add-WinUtilPackageId -Target $packagesWinget -PackageId $package.winget
            }
        }
    }

    return $packages
}
