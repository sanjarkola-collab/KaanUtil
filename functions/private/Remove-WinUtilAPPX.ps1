function Remove-WinUtilAPPX {
    <#

    .SYNOPSIS
        Removes all APPX packages that match the given name

    .PARAMETER Name
        The name of the APPX package to remove

    .EXAMPLE
        Remove-WinUtilAPPX -Name "Microsoft.Microsoft3DViewer"

    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param (
        $Name
    )

    Write-Host "Removing $Name"
    Write-WinUtilLog -Component "AppX" -Message "Removing AppX package pattern: $Name"

    $hasAppxShim = ($null -ne (Get-Command -Name 'Get-AppxPackage' -CommandType Function -ErrorAction SilentlyContinue)) -and
                   ($null -ne (Get-Command -Name 'Remove-AppxPackage' -CommandType Function -ErrorAction SilentlyContinue))

    if (-not $hasAppxShim -and $PSVersionTable.PSEdition -eq 'Core') {
        if (Get-Command -Name 'Invoke-WinUtilWindowsPowerShell' -ErrorAction SilentlyContinue) {
            $ps5Command = {
                $pkgPattern = $args[0]
                $failures = [System.Collections.Generic.List[string]]::new()
                $pkgs = Get-AppxPackage "*$pkgPattern*" -AllUsers | Sort-Object -Property PackageFullName -Unique
                if ($null -ne $pkgs) {
                    foreach ($pkg in $pkgs) {
                        try {
                            Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
                        } catch {
                            $failures.Add("Failed to remove AppX package $($pkg.PackageFullName): $($_.Exception.Message)")
                        }
                    }
                }
                if ($failures.Count -gt 0) {
                    Write-Output $failures
                }
            }

            $run = Invoke-WinUtilWindowsPowerShell -ScriptBlock $ps5Command -ArgumentList $Name
            if (-not $run.Success) {
                $failureDetails = ($run.Output | Out-String).Trim()
                Write-WinUtilLog -Level "ERROR" -Component "AppX" -Message "Failed to remove AppX package pattern $($Name): $failureDetails"
            } elseif ($null -ne $run.Output) {
                foreach ($errLine in @($run.Output)) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$errLine)) {
                        Write-WinUtilLog -Level "ERROR" -Component "AppX" -Message ([string]$errLine)
                    }
                }
            }

            Write-WinUtilLog -Component "AppX" -Message "AppX removal completed for package pattern: $Name"
            return
        }

        if (Get-Command -Name 'Import-KaanAppxCompatModule' -ErrorAction SilentlyContinue) {
            Import-KaanAppxCompatModule
        } elseif (-not (Get-Module -Name 'Appx' -ErrorAction SilentlyContinue)) {
            try {
                $null = Import-Module -Name 'Appx' -UseWindowsPowerShell -DisableNameChecking -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
            } catch {
                Write-Verbose "Appx uyumluluk modulu yuklenemedi: $($_.Exception.Message)"
            }
        }
    }

    # We explicitly loop through packages instead of using the pipeline because PowerShell 7 pipeline binding
    # for Remove-AppxPackage fails silently, and Get-AppxPackage -AllUsers returns duplicate objects for each user profile.
    $pkgs = Get-AppxPackage "*$Name*" -AllUsers | Sort-Object -Property PackageFullName -Unique
    if ($null -ne $pkgs) {
        foreach ($pkg in $pkgs) {
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
            }
            catch {
                Write-WinUtilLog -Level "ERROR" -Component "AppX" -Message "Failed to remove AppX package $($pkg.PackageFullName): $($_.Exception.Message)"
            }
        }
    }

    Write-WinUtilLog -Component "AppX" -Message "AppX removal completed for package pattern: $Name"
}
