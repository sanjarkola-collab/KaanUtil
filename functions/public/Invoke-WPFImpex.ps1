function Invoke-WPFImpex {
    <#

    .SYNOPSIS
        Handles importing and exporting of the checkboxes checked for the tweaks section

    .DESCRIPTION
        An export is a flat JSON array of every selected key: apps, tweaks, toggles, features,
        AppX, CrysisTweaks and CrysisConfig. Importing it restores the same selection.

    .PARAMETER type
        Indicates whether to 'import' or 'export'

    .PARAMETER Config
        The file to export to, or the file or URL to import from. Without it a dialog asks.

    .EXAMPLE
        Invoke-WPFImpex -type "export"

    #>
    param(
        $type,
        $Config = $null,

        # Add to the current selection instead of replacing it. Used when a preset has already
        # set a baseline that the imported file is meant to extend.
        [switch]$Merge,

        # Headless runs cannot show a dialog and must fail rather than applying a partial request.
        [switch]$ThrowOnError
    )

    function ConfigDialog {
        if (!$Config) {
            switch ($type) {
                "export" { $FileBrowser = New-Object System.Windows.Forms.SaveFileDialog }
                "import" { $FileBrowser = New-Object System.Windows.Forms.OpenFileDialog }
            }
            $FileBrowser.InitialDirectory = [Environment]::GetFolderPath('Desktop')
            $FileBrowser.Filter = "JSON Files (*.json)|*.json"
            $FileBrowser.ShowDialog() | Out-Null

            if ($FileBrowser.FileName -eq "") {
                return $null
            } else {
                return $FileBrowser.FileName
            }
        } else {
            return $Config
        }
    }

    $selectionListNames = @('selectedApps', 'selectedTweaks', 'selectedToggles', 'selectedFeatures', 'selectedAppx', 'selectedCrysisTweaks', 'selectedCrysisConfigs')

    switch ($type) {
        "export" {
            try {
                $Config = ConfigDialog
                if ($Config) {
                    $allConfs = [System.Collections.Generic.List[string]]::new()
                    foreach ($listName in $selectionListNames) {
                        foreach ($selectedKey in @($sync[$listName])) {
                            if (-not [string]::IsNullOrWhiteSpace($selectedKey) -and -not $allConfs.Contains([string]$selectedKey)) {
                                $allConfs.Add([string]$selectedKey)
                            }
                        }
                    }
                    if ($allConfs.Count -eq 0) {
                        Show-WinUtilMessage -Message (
                            "No settings are selected to export. Please select at least one app, tweak, toggle, feature, or AppX package before exporting."
                        ) -Title "Nothing to Export" -Button "OK" -Icon "Warning" | Out-Null
                        return
                    }

                    # -InputObject keeps a single selection an array; piping it would write a bare string.
                    # DryRun does not stop this: the file the user picked is a copy of the selection,
                    # not a change to the system.
                    $jsonFile = ConvertTo-Json -InputObject @($allConfs.ToArray())
                    Set-Content -LiteralPath $Config -Value $jsonFile -Encoding UTF8 -Force -ErrorAction Stop

                    if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) {
                        throw "The export file '$Config' was not written."
                    }
                    Write-WinUtilLog -Component "Impex" -Message "Secim disa aktarildi: $($allConfs.Count) oge -> $Config"

                    # The line that applies this file on another machine runs the local KaanUtil,
                    # not a script downloaded from the internet
                    $launcher = $null
                    if ($sync.KaanRoot) {
                        foreach ($candidate in @('Start-KaanUtil.ps1', 'output\KaanUtil.ps1')) {
                            $candidatePath = Join-Path $sync.KaanRoot $candidate
                            if (Test-Path -LiteralPath $candidatePath -PathType Leaf) {
                                $launcher = $candidatePath
                                break
                            }
                        }
                    }
                    if ($launcher) {
                        $commandLine = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$launcher`" -Config `"$Config`""
                        try {
                            Set-Clipboard -Value $commandLine -ErrorAction Stop
                            Write-WinUtilLog -Component "Impex" -Message "Uygulama komutu panoya kopyalandi: $commandLine"
                        } catch {
                            Write-WinUtilLog -Level "WARN" -Component "Impex" -Message "Komut panoya kopyalanamadi: $($_.Exception.Message)"
                        }
                    }
                }
            } catch {
                if ($ThrowOnError) { throw }
                Write-Error "An error occurred while exporting: $_"
                Show-WinUtilMessage -Message "Disa aktarma basarisiz: $($_.Exception.Message)" -Title "KaanUtil - Disa Aktar" -Button "OK" -Icon "Error" | Out-Null
            }
        }
        "import" {
            try {
                $Config = ConfigDialog
                if ($Config) {
                    try {
                        if ($Config -match '^https?://') {
                            try {
                                $jsonFile = (Invoke-WebRequest -Uri "$Config" -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop).Content | ConvertFrom-Json
                            } catch {
                                throw "Yapilandirma adresten indirilemedi (internet gerekli; yerel bir .json dosyasi da secilebilir): $($_.Exception.Message)"
                            }
                        } else {
                            $jsonFile = Get-Content -LiteralPath $Config -Raw -ErrorAction Stop | ConvertFrom-Json
                        }
                    } catch {
                        $message = "Failed to load the JSON file from the specified path or URL: $_"
                        if ($ThrowOnError) { throw $message }
                        Write-Error $message
                        Show-WinUtilMessage -Message "Yapilandirma dosyasi okunamadi: $($_.Exception.Message)" -Title "KaanUtil - Ice Aktar" -Button "OK" -Icon "Warning" | Out-Null
                        return
                    }
                    $isLegacyConfig = $jsonFile -is [System.Management.Automation.PSCustomObject] -and
                        $null -ne $jsonFile.PSObject.Properties["Install"] -and
                        $null -ne $jsonFile.PSObject.Properties["WPFInstall"]
                    if ($isLegacyConfig) {
                        Write-WinUtilLog -Component "Impex" -Message "Detected legacy WinUtil config structure; flattening import object."
                        # Legacy exports stored checkbox keys in WPFInstall and duplicated package
                        # source metadata in Install. Current package IDs come from the app catalog,
                        # so only the selection-key properties are restored.
                        $flattenedJson = @(
                            foreach ($property in $jsonFile.PSObject.Properties) {
                                if ($property.Name -notmatch '^WPF(?:Install|Tweaks|Toggle|Feature|Appx)') {
                                    continue
                                }

                                foreach ($selection in @($property.Value)) {
                                    if ($selection -is [string] -and -not [string]::IsNullOrWhiteSpace($selection)) {
                                        $selection
                                    }
                                }
                            }
                        )
                    } else {
                        # New style config: flat array of strings
                        $flattenedJson = @($jsonFile | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                    }

                    if (-not $flattenedJson) {
                        Show-WinUtilMessage -Message "The selected file contains no settings to import. No changes have been made." -Title "Empty Configuration" -Button "OK" -Icon "Warning" | Out-Null
                        return
                    }

                    # Replace unless this import is merging onto something already selected,
                    # which the headless path does when it is given a preset and a config
                    $replaceMode = @{}
                    if (-not $Merge) { $replaceMode["Replace"] = $true }

                    # Modern configs stay strict. Legacy configs can reference entries that no
                    # longer exist, so restore supported selections and report the retired keys.
                    if ($isLegacyConfig) {
                        $skippedSelections = @(Update-WinUtilSelections -flatJson $flattenedJson @replaceMode -SkipUnknown)

                        if ($skippedSelections.Count -gt 0) {
                            $skippedSummary = $skippedSelections -join ", "
                            Write-WinUtilLog -Component "Impex" -Level "WARN" -Message "Skipped unsupported legacy selections: $skippedSummary"
                        }

                        if ($skippedSelections.Count -eq @($flattenedJson).Count) {
                            if ($sync.Form) {
                                Show-WinUtilMessage -Message "This legacy configuration contains no settings supported by this version of WinUtil. No changes have been made." -Title "Unsupported Legacy Configuration" -Icon "Warning" | Out-Null
                            }
                            return
                        }

                        if ($skippedSelections.Count -gt 0) {
                            $skippedDisplay = @($skippedSelections | Select-Object -First 10) -join ", "
                            if ($skippedSelections.Count -gt 10) {
                                $skippedDisplay += "`n...and $($skippedSelections.Count - 10) more. See the WinUtil log for details."
                            }
                            if ($sync.Form) {
                                Show-WinUtilMessage -Message "Supported settings were imported. The following retired settings were skipped:`n`n$skippedDisplay" -Title "Legacy Configuration Partially Imported" -Icon "Warning" | Out-Null
                            }
                        }
                    } else {
                        # Build and validate every imported selection before replacing the current
                        # state. This keeps a malformed config from leaving partial selections behind.
                        Update-WinUtilSelections -flatJson $flattenedJson @replaceMode
                    }

                    if ($sync.Form) {
                        # Toggles apply the moment they switch, so only the ones this file names are
                        # switched on. Their controls live on the Tweaks tab, which is built now if
                        # the warmup has not reached it yet.
                        $importedToggles = @(
                            foreach ($importedKey in $flattenedJson) {
                                $resolved = Resolve-WinUtilSelectionKey -Key $importedKey
                                if ($resolved.List -eq 'selectedToggles') { $resolved.Key }
                            }
                        )
                        $missingToggles = @($importedToggles | Where-Object { $sync[$_] -isnot [System.Windows.Controls.CheckBox] })
                        if ($missingToggles.Count -gt 0 -and (Get-Command Initialize-WinUtilTabContent -ErrorAction SilentlyContinue)) {
                            Initialize-WinUtilTabContent -TabName "Tweaks"
                            $missingToggles = @($importedToggles | Where-Object { $sync[$_] -isnot [System.Windows.Controls.CheckBox] })
                        }

                        Reset-WPFCheckBoxes -doToggles $true -ToggleKeys $importedToggles

                        if ($missingToggles.Count -gt 0) {
                            Write-WinUtilLog -Level "WARN" -Component "Impex" -Message "Anahtar(lar) acilamadi, denetimleri henuz yok: $($missingToggles -join ', ')"
                            Show-WinUtilMessage -Message "Su anahtarlar (toggle) secildi ama acilamadi, cunku Tweaks sekmesi henuz hazir degil:`n`n$($missingToggles -join ', ')`n`nTweaks sekmesini acip elle acabilirsiniz." -Title "KaanUtil - Ice Aktar" -Button "OK" -Icon "Warning" | Out-Null
                        }
                    }
                }
            } catch {
                if ($ThrowOnError) { throw }
                Write-Error "An error occurred while importing: $_"
                Show-WinUtilMessage -Message "Ice aktarma basarisiz, mevcut secim degistirilmedi:`n`n$($_.Exception.Message)" -Title "KaanUtil - Ice Aktar" -Button "OK" -Icon "Warning" | Out-Null
            }
        }
    }
}
