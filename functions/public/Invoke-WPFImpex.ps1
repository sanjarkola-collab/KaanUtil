function Invoke-WPFImpex {
    <#

    .SYNOPSIS
        Handles importing and exporting of the checkboxes checked for the tweaks section

    .DESCRIPTION
        An export is a flat JSON array of every selected key: apps, tweaks, toggles, features,
        AppX, CrysisTweaks and CrysisConfig. Importing it restores the same selection.

        In DryRun an export only logs what it would write: no file, no clipboard. An import still
        loads the selection, but switches no toggle on (see Reset-WPFCheckBoxes).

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

    function Show-WPFImpexConfigDialog {
        if (!$Config) {
            Add-Type -AssemblyName System.Windows.Forms
            switch ($type) {
                "export" { $FileBrowser = New-Object System.Windows.Forms.SaveFileDialog }
                "import" { $FileBrowser = New-Object System.Windows.Forms.OpenFileDialog }
            }
            $FileBrowser.InitialDirectory = [Environment]::GetFolderPath('Desktop')
            $FileBrowser.Filter = "JSON Dosyaları (*.json)|*.json"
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
                $Config = Show-WPFImpexConfigDialog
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
                        if ($ThrowOnError) {
                            throw "No settings are selected to export. Please select at least one app, tweak, toggle, feature, or AppX package before exporting."
                        }
                        Show-WinUtilMessage -Message (
                            "Dışa aktarılacak hiçbir ayar seçilmedi. Dışa aktarmadan önce en az bir uygulama, ayar, anahtar, özellik veya AppX paketi seçin."
                        ) -Title "Dışa Aktarılacak Öğe Yok" -Button "OK" -Icon "Warning" | Out-Null
                        return
                    }

                    # DryRun writes no file outside TEMP and leaves the clipboard alone
                    if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true) {
                        Write-WinUtilLog -Component "Impex" -Message "[DryRun] Secim $Config dosyasina yazilacakti ($($allConfs.Count) oge); dosya ve pano degistirilmedi."
                        Show-WinUtilMessage -Message "DryRun acik: secim ($($allConfs.Count) oge) su dosyaya yazilmadi:`n`n$Config`n`nDisa aktarmak icin DryRun'i kapatin." -Title "KaanUtil - Disa Aktar" -Button "OK" -Icon "Information" | Out-Null
                        return
                    }

                    # -InputObject keeps a single selection an array; piping it would write a bare string.
                    $jsonFile = ConvertTo-Json -InputObject @($allConfs.ToArray()) -Depth 4
                    Set-Content -LiteralPath $Config -Value $jsonFile -Encoding UTF8 -Force -ErrorAction Stop

                    if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) {
                        throw "The export file '$Config' was not written."
                    }
                    Write-WinUtilLog -Component "Impex" -Message "Secim disa aktarildi: $($allConfs.Count) oge -> $Config"

                    # The line that applies this file on another machine runs the local KaanUtil,
                    # not a script downloaded from the internet
                    $launcher = $null
                    $syncRef = $sync
        $kaanRoot = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['KaanRoot'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['KaanRoot']) { $syncRef.KaanRoot } else { $null }
                    if ($kaanRoot) {
                        foreach ($candidate in @('Start-KaanUtil.ps1', 'output\KaanUtil.ps1')) {
                            $candidatePath = Join-Path $kaanRoot $candidate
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
            # Once the lists are replaced a later failure must not claim the selection is unchanged
            $selectionReplaced = $false
            $checkboxesSynced = $false
            try {
                $Config = Show-WPFImpexConfigDialog
                if ($Config) {
                    $hasForm = $null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and ($null -ne $sync['Form'])
                    try {
                        if ($Config -cmatch '^(?i)http://') {
                            throw "Guvenlik geregi sifresiz http:// adresi reddedildi; https:// kullanin."
                        }
                        if ($Config -cmatch '^(?i)https://') {
                            try {
                                $rawJson = (Invoke-WebRequest -Uri "$Config" -UseBasicParsing -TimeoutSec 15 -ErrorAction Stop).Content
                            } catch {
                                throw "Yapilandirma adresten indirilemedi (internet gerekli; yerel bir .json dosyasi da secilebilir): $($_.Exception.Message)"
                            }
                        } else {
                            $rawJson = Get-Content -LiteralPath $Config -Raw -Encoding UTF8 -ErrorAction Stop
                        }
                        $isJsonArrayRoot = ([string]$rawJson).TrimStart([char]0xFEFF).TrimStart().StartsWith('[')
                        $jsonFile = $rawJson | ConvertFrom-Json
                    } catch {
                        $message = "Failed to load the JSON file from the specified path or URL: $_"
                        if ($ThrowOnError) { throw $message }
                        Write-Error $message
                        if ($hasForm) {
                            Show-WinUtilMessage -Message "Yapilandirma dosyasi okunamadi: $($_.Exception.Message)" -Title "KaanUtil - Ice Aktar" -Button "OK" -Icon "Warning" | Out-Null
                        }
                        return
                    }
                    $isLegacyConfig = $jsonFile -is [System.Management.Automation.PSCustomObject] -and
                        $null -ne $jsonFile.PSObject.Properties["Install"] -and
                        $null -ne $jsonFile.PSObject.Properties["WPFInstall"]
                    $isV2Envelope = $jsonFile -is [System.Management.Automation.PSCustomObject] -and
                        $null -ne $jsonFile.PSObject.Properties["schemaVersion"] -and
                        $null -ne $jsonFile.PSObject.Properties["selections"]
                    if ($isV2Envelope) {
                        Write-WinUtilLog -Component "Impex" -Message "Detected KaanUtil v2 config envelope (schemaVersion $($jsonFile.schemaVersion))."
                        $importEntries = @($jsonFile.selections | Where-Object { $null -ne $_ })
                        $nonStringEntries = @($importEntries | Where-Object { $_ -isnot [string] })
                        if ($nonStringEntries.Count -gt 0) {
                            throw "v2 config selections icinde metin olmayan oge var."
                        }
                        $flattenedJson = @($importEntries | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                    } elseif ($isLegacyConfig) {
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
                        # New style config: flat array of strings. A number, true/false or an
                        # object in it means the file is damaged, so the whole import is refused
                        # rather than turning 5 into the key '5'.
                        if (-not $isJsonArrayRoot) {
                            throw "Yapilandirma dosyasi bir JSON dizisi (string[]) veya gecerli v2/eski nesne olmali."
                        }
                        $importEntries = @($jsonFile | Where-Object { $null -ne $_ })
                        $nonStringEntries = @($importEntries | Where-Object { $_ -isnot [string] })
                        if ($nonStringEntries.Count -gt 0) {
                            $nonStringExamples = @($nonStringEntries | Select-Object -First 3 | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress -Depth 3 }) -join ', '
                            throw "Dosyada metin olmayan $($nonStringEntries.Count) oge var ($nonStringExamples); dosya bozuk."
                        }
                        $flattenedJson = @($importEntries | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                    }

                    if (-not $flattenedJson) {
                        if ($ThrowOnError) { throw "Secilen dosya ice aktarilacak ayar icermiyor." }
                        if ($hasForm) {
                            Show-WinUtilMessage -Message "Seçilen dosya içe aktarılacak ayar içermiyor. Hiçbir değişiklik yapılmadı." -Title "Boş Yapılandırma" -Button "OK" -Icon "Warning" | Out-Null
                        }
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
                        # With nothing usable Update-WinUtilSelections returns before touching a list
                        $selectionReplaced = ($skippedSelections.Count -lt @($flattenedJson).Count)

                        if ($skippedSelections.Count -gt 0) {
                            $skippedSummary = $skippedSelections -join ", "
                            Write-WinUtilLog -Component "Impex" -Level "WARN" -Message "Skipped unsupported legacy selections: $skippedSummary"
                        }

                        if ($skippedSelections.Count -eq @($flattenedJson).Count) {
                            if ($hasForm) {
                                Show-WinUtilMessage -Message "Bu eski yapılandırma dosyası KaanUtil'in bu sürümü tarafından desteklenen hiçbir ayar içermiyor. Hiçbir değişiklik yapılmadı." -Title "Desteklenmeyen Eski Yapılandırma" -Icon "Warning" | Out-Null
                            }
                            return
                        }

                        if ($skippedSelections.Count -gt 0) {
                            $skippedDisplay = @($skippedSelections | Select-Object -First 10) -join ", "
                            if ($skippedSelections.Count -gt 10) {
                                $skippedDisplay += "`n...ve $($skippedSelections.Count - 10) tane daha. Ayrıntılar için KaanUtil günlüğüne bakın."
                            }
                            if ($hasForm) {
                                Show-WinUtilMessage -Message "Desteklenen ayarlar içe aktarıldı. Artık kullanılmayan şu ayarlar atlandı:`n`n$skippedDisplay" -Title "Eski Yapılandırma Kısmen İçe Aktarıldı" -Icon "Warning" | Out-Null
                            }
                        }
                    } else {
                        # Build and validate every imported selection before replacing the current
                        # state. This keeps a malformed config from leaving partial selections behind.
                        Update-WinUtilSelections -flatJson $flattenedJson @replaceMode
                        $selectionReplaced = $true
                    }

                    if ($hasForm) {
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
                        $checkboxesSynced = $true

                        if ($missingToggles.Count -gt 0) {
                            # Claimed but still being built lower on the call stack (a click or the
                            # warmup): the controls appear in a moment, so the import can simply be
                            # repeated then
                            $tweaksBuilding = (Get-Command Test-WinUtilTabBuilding -ErrorAction SilentlyContinue) -and (Test-WinUtilTabBuilding -TabName "Tweaks")
                            $retryHint = if ($tweaksBuilding) { "Tweaks sekmesi su an olusturuluyor; birkac saniye sonra ice aktarmayi tekrarlayin." } else { "Tweaks sekmesini acip elle acabilirsiniz." }
                            Write-WinUtilLog -Level "WARN" -Component "Impex" -Message "Anahtar(lar) acilamadi, denetimleri henuz yok: $($missingToggles -join ', ')"
                            Show-WinUtilMessage -Message "Su anahtarlar (toggle) secildi ama acilamadi, cunku Tweaks sekmesi henuz hazir degil:`n`n$($missingToggles -join ', ')`n`n$retryHint" -Title "KaanUtil - Ice Aktar" -Button "OK" -Icon "Warning" | Out-Null
                        }
                    }
                }
            } catch {
                $importError = $_

                # The lists already hold the file's selection. Tick the boxes to match them, without
                # switching any toggle, so the window does not show one selection and hold another.
                $resyncError = $null
                $hasForm = $null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and ($null -ne $sync['Form'])
                if ($selectionReplaced -and -not $checkboxesSynced -and $hasForm) {
                    try {
                        Reset-WPFCheckBoxes -doToggles $false
                    } catch {
                        $resyncError = $_
                        Write-WinUtilLog -Level "WARN" -Component "Impex" -Message "Kutular secimle esitlenemedi: $($_.Exception.Message)"
                    }
                }

                if ($ThrowOnError) { throw $importError }
                Write-Error "An error occurred while importing: $importError"

                if (-not $selectionReplaced) {
                    $failureMessage = "Ice aktarma basarisiz, mevcut secim degistirilmedi:`n`n$($importError.Exception.Message)"
                } elseif ($checkboxesSynced) {
                    $failureMessage = "Secim ice aktarildi ve kutular isaretlendi, ancak sonrasinda bir hata olustu:`n`n$($importError.Exception.Message)"
                } elseif (-not $hasForm) {
                    $failureMessage = "Secim ice aktarildi, ancak sonrasinda bir hata olustu:`n`n$($importError.Exception.Message)"
                } elseif ($null -eq $resyncError) {
                    $failureMessage = "Secim ice aktarildi ama tamamlanamadi:`n`n$($importError.Exception.Message)`n`nKutular yeni secime gore isaretlendi. Dosyadaki anahtarlarin (toggle) hepsi acilmamis olabilir; Tweaks sekmesinden kontrol edin."
                } else {
                    $failureMessage = "Secim ice aktarildi ama kutular secimle esitlenemedi:`n`n$($importError.Exception.Message)`n`nGorunen isaretler secimle uyusmayabilir; sekmeyi yeniden acin."
                }
                Show-WinUtilMessage -Message $failureMessage -Title "KaanUtil - Ice Aktar" -Button "OK" -Icon "Warning" | Out-Null
            }
        }
    }
}
