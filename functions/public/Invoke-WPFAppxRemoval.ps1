function Invoke-WPFAppxRemoval {
    <#

    .SYNOPSIS
        Removes the selected AppX packages

    #>

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if (Get-Command -Name 'Test-KaanDryRunBlocked' -ErrorAction SilentlyContinue) {
        if (Test-KaanDryRunBlocked -Action 'AppX Removal') { return }
    } elseif ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true) {
        Write-WinUtilLog -Level "INFO" -Component "AppX" -Message "[DryRun] AppX kaldirma atlandi."
        return
    }

    $rawAppx = if ($null -eq $syncRef) {
        $null
    } elseif ($syncRef -is [System.Collections.IDictionary]) {
        $syncRef['selectedAppx']
    } elseif ($null -ne $syncRef.PSObject.Properties['selectedAppx']) {
        $syncRef.selectedAppx
    } else {
        $null
    }
    $selectedAppx = @(if ($null -ne $rawAppx) { $rawAppx } else { @() })

    if ($selectedAppx.Count -eq 0) {
        Show-WinUtilMessage -Message "AppX paketi secilmedi." -Title "KaanUtil - AppX" -Button "OK" -Icon "Warning"
        return
    }

    if (Get-Command -Name 'Test-KaanAppxProtected' -ErrorAction SilentlyContinue) {
        $protectedSelected = @($selectedAppx | Where-Object { Test-KaanAppxProtected -PackageIdOrKey $_ })
        if ($protectedSelected.Count -gt 0) {
            $includeProtected = $false
            if ((Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) -and (Test-WinUtilUIAlive)) {
                $ans = Show-WinUtilMessage -Message ("Secilenler arasinda $($protectedSelected.Count) adet korunan sistem/uygulama paketi var:`n`n" + ($protectedSelected -join ", ") + "`n`nBunlari da kaldirmak istiyor musunuz? (Hayir derseniz yalnizca guvenli paketler kaldirilir)") -Title "KaanUtil - Korunan AppX Uyarisi" -Button "YesNo" -Icon "Warning"
                $includeProtected = ($ans -eq "Yes")
            }
            if (-not $includeProtected) {
                $selectedAppx = @($selectedAppx | Where-Object { $protectedSelected -notcontains $_ })
                Write-WinUtilLog -Level "WARN" -Component "AppX" -Message "Korunan AppX paketleri atlandi: $($protectedSelected -join ', ')"
                if ($selectedAppx.Count -eq 0) {
                    return
                }
            }
        }
    }

    $configs = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['configs'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['configs']) { $syncRef.configs } else { $null }
    $appxHash = if ($null -ne $configs -and ($configs -is [System.Collections.IDictionary])) { $configs['appxHashtable'] } elseif ($null -ne $configs -and $null -ne $configs.PSObject.Properties['appxHashtable']) { $configs.appxHashtable } else { $null }

    Start-WinUtilJob -Name "AppX" -Description "Removing AppX packages" -Parameters @{
        Selected = $selectedAppx
        Apps = $appxHash
    } -ScriptBlock {
        param($Selected, $Apps)

        $total = @($Selected).Count
        $packageList = [System.Collections.Generic.List[string]]::new()
        Write-WinUtilLog -Component "AppX" -Message "Starting AppX removal for $total selected package(s)."

        for ($index = 0; $index -lt $total; $index++) {
            $key = $Selected[$index]
            if ($null -eq $Apps -or -not ($Apps -is [System.Collections.IDictionary]) -or -not $Apps.Contains($key) -or $null -eq $Apps[$key]) {
                Write-WinUtilLog -Level "WARN" -Component "AppX" -Message "Tanimsiz AppX anahtari atlandi: $key"
                continue
            }
            $app = $Apps[$key]
            $position = $index + 1
            Step-WinUtilJob -Status "Removing $($app.Content) ($position/$total)" -Percent ([int](($index / $total) * 90))

            if ($key -eq "WPFAppxMicrosoft_XboxGamingOverlay") {
                # Making sure Game Bar isn't running
                Write-WinUtilLog -Component "AppX" -Message "Stopping GameBarFTServer before removing Xbox Gaming Overlay."
                Stop-Process -Name GameBarFTServer -Force -Confirm:$false -ErrorAction SilentlyContinue

                # This stops annoying ms-gamebar popup when launching games.
                Write-WinUtilLog -Component "AppX" -Message "Disabling Game DVR capture before removing Xbox Gaming Overlay."
                $gameDvrPath = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR'
                if (-not (Test-Path -LiteralPath $gameDvrPath)) {
                    New-Item -Path $gameDvrPath -Force -ErrorAction SilentlyContinue | Out-Null
                }
                Set-ItemProperty -Path $gameDvrPath -Name AppCaptureEnabled -Type DWord -Value 0 -Force -ErrorAction SilentlyContinue
            }

            if ($key -eq "WPFAppxMicrosoft_WindowsNotepad") {
                Write-WinUtilLog -Component "AppX" -Message "Stopping Notepad before removing Notepad package."
                Stop-Process -Name Notepad -Force -Confirm:$false -ErrorAction SilentlyContinue
            }

            Write-Host "Removing $($app.Content)"
            Write-WinUtilLog -Component "AppX" -Message "Removing $($app.Content) ($($app.PackageId))."
            Remove-WinUtilAPPX -Name $app.PackageId
            $packageList.Add($app.PackageId)

            if ($key -eq "WPFAppxMSTeams") {
                # Uninstalls Microsoft Teams Meeting Add-in for Microsoft Office
                Write-WinUtilLog -Component "AppX" -Message "Uninstalling Microsoft Teams meeting add-in package."
                try {
                    Get-Package -Name "Microsoft Teams*" -ErrorAction SilentlyContinue | Uninstall-Package -Force
                } catch {
                    Write-WinUtilLog -Level "WARN" -Component "AppX" -Message "Microsoft Teams meeting add-in kaldirilamadi: $($_.Exception.Message)"
                }
            }

            Step-WinUtilJob -Status "Removed $($app.Content) ($position/$total)" -Percent ([int](($position / $total) * 90))
        }

        if ($packageList.Count -gt 0) {
            Step-WinUtilJob -Status "Removing provisioned AppX packages" -Percent 90
            Remove-WinUtilProvisionedAPPX -PackageList $packageList.ToArray()
        }
    }
}
