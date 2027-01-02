function Get-KaanCrysisClassName {
    <#
    .SYNOPSIS
        Display name of an entry's class (its Chip field).
    #>
    param([string]$Chip)

    switch (([string]$Chip).Trim().ToLowerInvariant()) {
        "hardening" { return "Sertleştirme" }
        "latency" { return "Gecikme" }
        "network" { return "Ağ" }
        "debloat" { return "Temizlik" }
        "diag" { return "Teşhis" }
        "backup" { return "Yedek" }
        "privacy" { return "Gizlilik" }
        default { return "Ayar" }
    }
}

function Get-KaanCrysisEntryLabels {
    <#
    .SYNOPSIS
        The labels one Crysis entry carries, from its Risk, Tags and ExclusiveGroup fields.
    .DESCRIPTION
        Shown in the entry's tooltip and searched with it. An irreversible entry is not also
        called reversible, whatever its tags say.
    .OUTPUTS
        The label texts, in display order.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param($Info)

    $risk = ([string]$Info.Risk).Trim().ToLowerInvariant()
    $groupProperty = $Info.PSObject.Properties['ExclusiveGroup']
    $hasGroup = $null -ne $groupProperty -and -not [string]::IsNullOrWhiteSpace([string]$groupProperty.Value)

    # Built once per session; it is the same for every entry
    if ($null -eq $script:KaanCrysisTagMap) {
        $tagMap = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $tagMap["Reboot"] = "Yeniden başlatma"
        $tagMap["Internet"] = "İnternet gerekli"
        $tagMap["Online"] = "İnternet gerekli"
        $tagMap["Laptop Risk"] = "Dizüstü riski"
        $tagMap["Reversible"] = "Geri alınabilir"
        $tagMap["Read-Only"] = "Salt okunur"
        $tagMap["Irreversible"] = "Geri alınamaz"
        $script:KaanCrysisTagMap = $tagMap
    }
    $tagMap = $script:KaanCrysisTagMap

    $labels = [System.Collections.Generic.List[string]]::new()
    switch ($risk) {
        "safe" { $labels.Add("Güvenli") }
        "caution" { $labels.Add("Dikkat") }
        "irreversible" { $labels.Add("Geri alınamaz") }
    }

    foreach ($tag in @($Info.Tags)) {
        $tagText = [string]$tag
        if ([string]::IsNullOrWhiteSpace($tagText) -or -not $tagMap.ContainsKey($tagText)) {
            continue
        }
        if ($risk -eq "irreversible" -and [string]::Equals($tagText, "Reversible", [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        $label = $tagMap[$tagText]
        if (-not $labels.Contains($label)) {
            $labels.Add($label)
        }
    }

    if ($hasGroup) {
        $labels.Add("Tek seçim")
    }
    return $labels.ToArray()
}

function Get-KaanCrysisEntryToolTip {
    <#
    .SYNOPSIS
        Full title, description, class, labels and source of an entry, plus its preset key.
    .DESCRIPTION
        The plain control only carries the description; the Crysis entries have more to say
        before they are applied, and a button or switch has to say that it runs at once.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        $Info,

        [string]$Title,

        # A button or a switch: clicking it runs the action, nothing waits for 'Seçilenleri Uygula'
        [switch]$RunsAtOnce
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($Title)) {
        [void]$lines.Add($Title)
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Info.Description)) {
        if ($lines.Count -gt 0) {
            [void]$lines.Add("")
        }
        [void]$lines.Add([string]$Info.Description)
    }
    [void]$lines.Add("")
    [void]$lines.Add("Sınıf: $(Get-KaanCrysisClassName -Chip ([string]$Info.Chip))")
    $labels = @(Get-KaanCrysisEntryLabels -Info $Info)
    if ($labels.Count -gt 0) {
        [void]$lines.Add("Etiketler: $($labels -join ', ')")
    }
    $group = [string]$Info.ExclusiveGroup
    if (-not [string]::IsNullOrWhiteSpace($group)) {
        [void]$lines.Add("Tek seçim grubu: $group (bu gruptan aynı anda yalnız biri uygulanabilir)")
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Info.Source)) {
        [void]$lines.Add("Kaynak: $([string]$Info.Source)")
    }
    $link = if ($Info.link) { [string]$Info.link } else { [string]$Info.Link }
    if (-not [string]::IsNullOrWhiteSpace($link)) {
        [void]$lines.Add("Belge: $link")
    }
    if ($RunsAtOnce) {
        [void]$lines.Add("")
        [void]$lines.Add("Tıklanınca hemen çalışır.")
    }
    return (Get-WinUtilEntryToolTip -Description ($lines -join "`n") -Key $Name)
}

function Set-KaanCrysisStatusText {
    <#
    .SYNOPSIS
        Shows an entry's live 'Uygulandı' text for the state Get-KaanCrysisEntryState read.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [hashtable]$Record,
        $State
    )

    $statusText = $Record.StatusText
    if ($null -eq $statusText) {
        return
    }
    $Record.State = $State
    switch ([string]$State) {
        "Applied" {
            $statusText.Text = "✓ Uygulandı"
            $statusText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "SuccessGlowColor")
            $statusText.Visibility = [System.Windows.Visibility]::Visible
        }
        "Partial" {
            $statusText.Text = "Kısmen uygulandı"
            $statusText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "WarningGlowColor")
            $statusText.Visibility = [System.Windows.Visibility]::Visible
        }
        default {
            $statusText.Visibility = [System.Windows.Visibility]::Collapsed
        }
    }
}

function Invoke-KaanUiYield {
    <#
    .SYNOPSIS
        Lets the interface process input once, from inside a long build on the interface thread.
    #>
    param()

    if (-not (Test-WinUtilUIAlive)) {
        return
    }
    $frame = [System.Windows.Threading.DispatcherFrame]::new()
    $null = $sync.Form.Dispatcher.BeginInvoke(
        [System.Windows.Threading.DispatcherPriority]::Background,
        [System.Windows.Threading.DispatcherOperationCallback]{
            param($dispatcherFrame)
            $dispatcherFrame.Continue = $false
            return $null
        },
        $frame)
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
}

function Initialize-WPFCrysisTab {
    <#
    .SYNOPSIS
        Adds what only the CrysisConfig and CrysisTweaks tabs have to their rendered panel.
    .DESCRIPTION
        Invoke-WPFUIElements has already drawn the panel as plain columns of checkboxes, buttons
        and switches. This reads that tree once and keeps the tab's view in
        $sync.KaanCrysisViews: a record per entry (its control, its category and the text the
        search looks in) and a section per category label. Then it

          - gives each control the entry's full tooltip (class, labels, exclusive group, source);
          - shows '✓ Uygulandı' beside a registry or service entry that already holds its values
            (read-only, see Get-KaanCrysisEntryState) and starts the VPN Guard switch from the
            real scheduled task instead of a default;
          - keeps the counter in the action bar in step with the tab's selection list;
          - connects the tab's own search box, filtered after a short pause in typing.

        Everything here runs on the interface thread, and nothing changes the system. The
        checkboxes keep the handlers the renderer gave them; the counter is one more handler.
    .PARAMETER Layout
        The tab's row of Get-KaanCrysisTabLayout.
    .PARAMETER ConfigVariable
        The config the panel was drawn from.
    .PARAMETER TargetGrid
        The panel Invoke-WPFUIElements filled.
    #>
    param(
        [Parameter(Mandatory)]
        [hashtable]$Layout,

        [Parameter(Mandatory)]
        [PSCustomObject]$ConfigVariable,

        [Parameter(Mandatory)]
        $TargetGrid,

        # Answer the interface between entries, as the renderer does: the tab is being built while
        # the window is already on screen, and its live state reads add up to a noticeable pause
        [switch]$Yield
    )

    if ($null -eq $sync.KaanCrysisViews) {
        $sync.KaanCrysisViews = @{}
    }
    # A tab drawn again replaces its view; the old view's pending search must not fire
    $previousView = $sync.KaanCrysisViews[$Layout.Tab]
    if ($null -ne $previousView -and $null -ne $previousView.Timer) {
        $previousView.Timer.Stop()
    }
    $view = @{
        Tab = $Layout.Tab
        Layout = $Layout
        Records = [System.Collections.Generic.List[hashtable]]::new()
        Sections = [System.Collections.Generic.List[hashtable]]::new()
        Columns = [System.Collections.Generic.List[hashtable]]::new()
        CardCount = 0
        ActionCount = 0
        AppliedCount = 0
        Timer = $null
    }
    $sync.KaanCrysisViews[$Layout.Tab] = $view
    if (-not [string]::IsNullOrEmpty($Layout.LegacyTab)) {
        $sync.KaanCrysisViews[$Layout.LegacyTab] = $view
    }

    # ---- one pass over the drawn panel: column border, category label, entry rows -------------
    $yieldClock = [System.Diagnostics.Stopwatch]::StartNew()
    # Copies, not the live collections: the yields below let input run, and a handler that adds
    # or removes a child would end a live enumeration with 'Collection was modified'
    foreach ($column in @($TargetGrid.Children)) {
        if ($column -isnot [System.Windows.Controls.Border] -or $column.Child -isnot [System.Windows.Controls.DockPanel]) {
            continue
        }
        $itemsPanel = $null
        foreach ($dockChild in $column.Child.Children) {
            $itemsPanel = $dockChild
            break
        }
        if ($itemsPanel -is [System.Windows.Controls.ScrollViewer]) {
            $itemsPanel = $itemsPanel.Content
        }
        if ($itemsPanel -isnot [System.Windows.Controls.StackPanel]) {
            continue
        }

        $columnRecord = @{ Border = $column; Visible = 0 }
        $view.Columns.Add($columnRecord)
        $section = $null

        foreach ($item in @($itemsPanel.Children)) {
            if ($Yield -and $yieldClock.ElapsedMilliseconds -ge 25) {
                $yieldClock.Restart()
                Invoke-KaanUiYield
            }
            if ($item -is [System.Windows.Controls.Label]) {
                $section = @{ Label = $item; Column = $columnRecord; Name = [string]$item.Content; Visible = 0 }
                $view.Sections.Add($section)
                continue
            }
            if ($null -eq $section) {
                continue
            }

            # A checkbox sits in a row of its own; buttons and switches are the item itself
            $control = $null
            $kind = $null
            if ($item -is [System.Windows.Controls.StackPanel]) {
                foreach ($rowChild in $item.Children) {
                    if ($rowChild -is [System.Windows.Controls.CheckBox]) {
                        $control = $rowChild
                        break
                    }
                }
                $kind = "Checkbox"
            } elseif ($item -is [System.Windows.Controls.Primitives.ToggleButton]) {
                $control = $item
                $kind = "Switch"
            } elseif ($item -is [System.Windows.Controls.Button]) {
                $control = $item
                $kind = "Button"
            }
            if ($null -eq $control -or [string]::IsNullOrEmpty($control.Name)) {
                continue
            }
            $entryProperty = $ConfigVariable.PSObject.Properties[$control.Name]
            if ($null -eq $entryProperty) {
                continue
            }

            $info = $entryProperty.Value
            $contentValues = @($info.Content)
            $title = [string]$contentValues[0]
            $contentOff = if ($contentValues.Count -ge 2) { [string]$contentValues[1] } else { $title }

            $control.ToolTip = Get-KaanCrysisEntryToolTip -Name $control.Name -Info $info -Title $title -RunsAtOnce:($kind -ne "Checkbox")

            $rawRisk = if (-not [string]::IsNullOrWhiteSpace([string]$info.RiskLevel)) { [string]$info.RiskLevel } else { [string]$info.Risk }
            $normRisk = switch ($rawRisk.Trim().ToLowerInvariant()) {
                "safe"         { "Safe" }
                "moderate"     { "Moderate" }
                "caution"      { "Moderate" }
                "risky"        { "Risky" }
                "advanced"     { "Risky" }
                "irreversible" { "Risky" }
                default        { "" }
            }
            $record = @{
                Name = $control.Name
                Info = $info
                Kind = $kind
                RiskLevel = $normRisk
                Section = $section
                Element = $item
                StatusText = $null
                State = $null
                IsSwitch = ($kind -eq "Switch")
                Text = ConvertTo-KaanSearchFold -Text ((@(
                    $title, $contentOff, [string]$info.Description, $section.Name, $control.Name, [string]$info.ExclusiveGroup,
                    (@($info.Tags) -join " "), (Get-KaanCrysisClassName -Chip ([string]$info.Chip)), (@(Get-KaanCrysisEntryLabels -Info $info) -join " ")
                ) | Where-Object { $_ }) -join " ")
            }

            switch ($kind) {
                "Checkbox" {
                    $view.CardCount++
                    $control.Tag = $Layout.Tab
                    $control.Add_Checked({
                        param($source, $routedArgs)
                        $null = $routedArgs
                        $tabKey = [string]$source.Tag
                        $viewObj = if ($null -ne $sync.KaanCrysisViews) { $sync.KaanCrysisViews[$tabKey] } else { $null }
                        if ($null -ne $viewObj) {
                            $thisRec = $viewObj.Records | Where-Object { $_.Name -eq $source.Name } | Select-Object -First 1
                            $grp = if ($null -ne $thisRec -and $null -ne $thisRec.Info.PSObject.Properties['ExclusiveGroup']) { [string]$thisRec.Info.ExclusiveGroup } else { "" }
                            if (-not [string]::IsNullOrWhiteSpace($grp)) {
                                foreach ($other in $viewObj.Records) {
                                    if ($other.Name -ne $source.Name -and
                                        $null -ne $other.Info.PSObject.Properties['ExclusiveGroup'] -and
                                        [string]$other.Info.ExclusiveGroup -eq $grp -and
                                        $sync.ContainsKey($other.Name) -and $null -ne $sync[$other.Name] -and
                                        $sync[$other.Name].IsChecked -eq $true) {
                                        $sync[$other.Name].IsChecked = $false
                                    }
                                }
                            }
                        }
                        Update-KaanCrysisSelectionCount -TabName $tabKey
                    })
                    $control.Add_Unchecked({
                        param($source, $routedArgs)
                        $null = $routedArgs
                        Update-KaanCrysisSelectionCount -TabName ([string]$source.Tag)
                    })

                    # Only an entry described by registry/service fields or a live DPI profile can be judged
                    $dpiKeys = @('WPFAutoSelectDpi', 'WPFDpiTurkiyeGenel', 'WPFDpiTurkTelekom', 'WPFDpiTurkNet', 'WPFDpiSuperonline', 'WPFDpiBlacklistOnly', 'WPFDpiAggressive')
                    $isDeclarative = $null -ne $info.PSObject.Properties['registry'] -or $null -ne $info.PSObject.Properties['service'] -or ($dpiKeys -contains $control.Name)
                    if ($isDeclarative) {
                        $statusText = [System.Windows.Controls.TextBlock]::new()
                        # The window's implicit TextBlock style paints the label background
                        $statusText.Background = [System.Windows.Media.Brushes]::Transparent
                        $statusText.Margin = [System.Windows.Thickness]::new(8, 0, 0, 0)
                        $statusText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                        $statusText.SetResourceReference([System.Windows.Controls.TextBlock]::FontSizeProperty, "BadgeFontSize")
                        $statusText.Visibility = [System.Windows.Visibility]::Collapsed
                        $item.Children.Add($statusText) | Out-Null
                        $record.StatusText = $statusText

                        $state = Get-KaanCrysisEntryState -Info $info -Key $control.Name
                        Set-KaanCrysisStatusText -Record $record -State $state
                        if ($state -eq "Applied") {
                            $view.AppliedCount++
                        }
                    }
                }
                "Switch" {
                    $view.ActionCount++
                    $control.HorizontalAlignment = "Stretch"
                    $control.Width = [double]::NaN
                    $control.HorizontalContentAlignment = "Left"
                    # The switch shows the machine, not a default. Setting it only moves the
                    # caption: the renderer wired the click, not the check.
                    $control.IsChecked = ((Get-KaanCrysisSwitchState -Name $control.Name) -eq $true)
                }
                default {
                    $view.ActionCount++
                    # Stretch cleanly across the card width without overflowing 960px windows
                    # while keeping MinWidth >= 350 for full caption readability and contract tests.
                    $control.HorizontalAlignment = "Stretch"
                    $control.HorizontalContentAlignment = "Left"
                    $control.Width = [double]::NaN
                    $control.MinWidth = 350
                }
            }
            $view.Records.Add($record)
        }
    }

    # ---- search box --------------------------------------------------------------------------
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(160)
    $timer.Tag = $Layout.Tab
    $timer.Add_Tick({
        param($source, $tickArgs)
        $null = $tickArgs
        $source.Stop()
        Invoke-KaanCrysisSearch -TabName ([string]$source.Tag)
    })
    $view.Timer = $timer

    # Global SearchBar is already debounced & routed by Start-WinUtilUserInterface.ps1 via $sync.currentTab.
    # Only attach local TextChanged wiring when a standalone search box is passed (e.g. unit tests).
    $searchBox = $sync[$Layout.Search]
    if ($null -ne $searchBox -and $Layout.Search -ne "SearchBar" -and [string]$searchBox.Tag -ne $Layout.Tab) {
        $searchBox.Tag = $Layout.Tab
        $searchBox.Add_TextChanged({
            param($source, $changeArgs)
            $null = $changeArgs
            $searchView = $sync.KaanCrysisViews[[string]$source.Tag]
            if ($null -ne $searchView -and $null -ne $searchView.Timer) {
                $searchView.Timer.Stop()
                $searchView.Timer.Start()
            }
        })
        $searchBox.Add_PreviewKeyDown({
            param($source, $keyArgs)
            if ($keyArgs.Key -eq [System.Windows.Input.Key]::Escape -and -not [string]::IsNullOrEmpty($source.Text)) {
                $source.Text = ""
                $keyArgs.Handled = $true
            }
        })
    }

    Update-KaanCrysisSummary -TabName $Layout.Tab
    Update-KaanCrysisSelectionCount -TabName $Layout.Tab
    # A search typed while this was building (it yields) applies to the finished list
    Invoke-KaanCrysisSearch -TabName $Layout.Tab
}

function Update-KaanCrysisSummary {
    <#
    .SYNOPSIS
        Writes the entry counts under an advanced tab's title.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }
    $summary = if ($sync[$view.Layout.Summary]) { $sync[$view.Layout.Summary] } elseif ($view.Layout.LegacySummary) { $sync[$view.Layout.LegacySummary] } else { $null }
    if ($null -eq $summary) { return }

    # The XAML text is the tab's description; the counts are added after it
    if ($null -eq $summary.Tag) {
        $summary.Tag = [string]$summary.Text
    }
    $parts = [System.Collections.Generic.List[string]]::new()
    if ($view.CardCount -gt 0) { [void]$parts.Add("$($view.CardCount) ayar") }
    if ($view.ActionCount -gt 0) { [void]$parts.Add("$($view.ActionCount) tek tık işlem") }
    [void]$parts.Add("$($view.Sections.Count) bölüm")
    if ($view.AppliedCount -gt 0) { [void]$parts.Add("$($view.AppliedCount) ayar zaten uygulanmış") }
    $summary.Text = "$([string]$summary.Tag)  ·  $($parts -join '  ·  ')"
}

function Update-KaanCrysisSelectionCount {
    <#
    .SYNOPSIS
        Shows how many entries of an advanced tab are selected, in its action bar.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([string]$TabName)

    $layout = Get-KaanCrysisTabLayout -TabName $TabName
    if ($null -eq $layout) { return }
    $label = if ($sync[$layout.Count]) { $sync[$layout.Count] } elseif ($layout.LegacyCount) { $sync[$layout.LegacyCount] } else { $null }
    if ($null -eq $label) { return }

    $list = $sync[$layout.ListName]
    $keys = if ($null -ne $list) { @($list) } else { @() }
    if (Get-Command -Name "Format-WinUtilSelectionSummary" -ErrorAction SilentlyContinue) {
        $cfgKey = if ($layout.Tab -in @("KaanConfig", "CrysisConfig")) { "crysisconfig" } else { "crysistweaks" }
        $cfgSrc = if ($null -ne $sync.configs -and ($sync.configs -is [System.Collections.IDictionary])) {
            if ($sync.configs.Contains($cfgKey)) { $sync.configs[$cfgKey] } else { $null }
        } elseif ($null -ne $sync.configs -and $null -ne $sync.configs.PSObject.Properties[$cfgKey]) {
            $sync.configs.PSObject.Properties[$cfgKey].Value
        } else {
            $null
        }
        $summary = Format-WinUtilSelectionSummary -Keys $keys -ConfigSource $cfgSrc -UnitLabel "öğe"
        $label.Text = $summary.Text
        if ($null -ne $label.PSObject.Properties["ToolTip"]) { $label.ToolTip = $summary.ToolTip }
    } else {
        $label.Text = "$($keys.Count) öğe seçili"
    }
}

function Invoke-KaanCrysisSearch {
    <#
    .SYNOPSIS
        Filters an advanced tab by the global search box (and active Risk/HideApplied filters).
    .DESCRIPTION
        Every word typed has to appear in the entry's title, description, category, key, tags or
        labels (Turkish letters and case folded, see ConvertTo-KaanSearchFold). A category with
        no match is hidden with its label, and so is a column with none.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }

    $searchBox = if ($null -ne $sync[$view.Layout.Search]) { $sync[$view.Layout.Search] } elseif ($view.Layout.LegacySearch) { $sync[$view.Layout.LegacySearch] } else { $null }
    $query = if ($null -ne $searchBox) { (ConvertTo-KaanSearchFold -Text ([string]$searchBox.Text)).Trim() } else { "" }
    $terms = @($query -split '\s+' | Where-Object { -not [string]::IsNullOrEmpty($_) })

    $effectiveRisk = ""
    $riskControlName = if ($view.Tab -in @("KaanConfig", "CrysisConfig")) { "WPFKaanConfigRiskFilter" } else { "WPFKaanTweaksRiskFilter" }
    $riskCtrl = if ($null -ne $sync[$riskControlName]) { $sync[$riskControlName] } else { $sync["WPFRiskFilter"] }
    if ($null -ne $riskCtrl) {
        $rawRisk = if ($null -ne $riskCtrl.SelectedItem -and $null -ne $riskCtrl.SelectedItem.PSObject.Properties['Content']) {
            [string]$riskCtrl.SelectedItem.Content
        } elseif ($null -ne $riskCtrl.PSObject.Properties['Text']) {
            [string]$riskCtrl.Text
        } else { "" }
        $effectiveRisk = switch ($rawRisk.Trim().ToLowerInvariant()) {
            "güvenli"      { "Safe" }
            "guvenli"      { "Safe" }
            "safe"         { "Safe" }
            "orta"         { "Moderate" }
            "moderate"     { "Moderate" }
            "caution"      { "Moderate" }
            "riskli"       { "Risky" }
            "risky"        { "Risky" }
            "advanced"     { "Risky" }
            "irreversible" { "Risky" }
            default        { "" }
        }
    }

    $hideApplied = $false
    $hideControlName = if ($view.Tab -in @("KaanConfig", "CrysisConfig")) { "WPFKaanConfigHideApplied" } else { "WPFKaanTweaksHideApplied" }
    $hideCtrl = if ($null -ne $sync[$hideControlName]) { $sync[$hideControlName] } else { $sync["WPFHideAppliedToggle"] }
    if ($null -ne $hideCtrl -and $null -ne $hideCtrl.PSObject.Properties['IsChecked']) {
        $hideApplied = ($hideCtrl.IsChecked -eq $true)
    }

    $visible = [System.Windows.Visibility]::Visible
    $collapsed = [System.Windows.Visibility]::Collapsed

    foreach ($section in $view.Sections) {
        $section.Visible = 0
    }
    foreach ($column in $view.Columns) {
        $column.Visible = 0
    }
    foreach ($record in $view.Records) {
        $isMatch = $true
        foreach ($term in $terms) {
            if ($record.Text.IndexOf($term, [System.StringComparison]::Ordinal) -lt 0) {
                $isMatch = $false
                break
            }
        }
        if ($isMatch -and -not [string]::IsNullOrEmpty($effectiveRisk)) {
            $isMatch = ([string]$record.RiskLevel -eq $effectiveRisk)
        }
        if ($isMatch -and $hideApplied -and [string]$record.State -eq "Applied") {
            $isMatch = $false
        }
        $target = if ($isMatch) { $visible } else { $collapsed }
        if ($record.Element.Visibility -ne $target) {
            $record.Element.Visibility = $target
        }
        if ($isMatch) {
            $record.Section.Visible += 1
        }
    }

    $anyVisible = $false
    foreach ($section in $view.Sections) {
        $sectionTarget = if ($section.Visible -gt 0) { $visible } else { $collapsed }
        if ($section.Label.Visibility -ne $sectionTarget) {
            $section.Label.Visibility = $sectionTarget
        }
        if ($section.Visible -gt 0) {
            $anyVisible = $true
            $section.Column.Visible += $section.Visible
        }
    }
    foreach ($column in $view.Columns) {
        $columnTarget = if ($column.Visible -gt 0) { $visible } else { $collapsed }
        if ($column.Border.Visibility -ne $columnTarget) {
            $column.Border.Visibility = $columnTarget
        }
    }

    $emptyLabel = if ($sync[$view.Layout.Empty]) { $sync[$view.Layout.Empty] } elseif ($view.Layout.LegacyEmpty) { $sync[$view.Layout.LegacyEmpty] } else { $null }
    if ($null -ne $emptyLabel) {
        $emptyLabel.Visibility = if ($anyVisible) { $collapsed } else { $visible }
    }
}

function Update-KaanCrysisStatusBadges {
    <#
    .SYNOPSIS
        Re-reads the live state shown on a Crysis tab (READ-ONLY): the 'Uygulandı' texts and
        the switches. Invoke-WPFTab calls it each time an already built tab is opened again.
    .DESCRIPTION
        A switch is left alone while a job runs; the job may be the one changing it, and it
        puts the switch back itself if the change does not happen.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }

    $appliedCount = 0
    foreach ($record in $view.Records) {
        if ($null -ne $record.StatusText) {
            $state = Get-KaanCrysisEntryState -Info $record.Info -Key $record.Name
            Set-KaanCrysisStatusText -Record $record -State $state
            if ($state -eq "Applied") {
                $appliedCount++
            }
        }
        if ($record.IsSwitch -and -not $sync.ActiveJob) {
            $switchState = Get-KaanCrysisSwitchState -Name $record.Name
            if ($null -ne $switchState -and ($record.Element.IsChecked -eq $true) -ne $switchState) {
                $record.Element.IsChecked = $switchState
            }
        }
    }
    $view.AppliedCount = $appliedCount
    Update-KaanCrysisSummary -TabName $TabName
}
