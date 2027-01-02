function ConvertTo-KaanUiOrganizedData {
    <#
    .SYNOPSIS
        Transforms a configuration PSObject into panel/category/entry lists while skipping '_' metadata keys.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [object]$ConfigObject
    )

    $configHashtable = @{}
    foreach ($configProperty in $ConfigObject.PSObject.Properties) {
        if ($configProperty.Name.StartsWith('_', [System.StringComparison]::Ordinal)) {
            continue
        }
        $configHashtable[$configProperty.Name] = $configProperty.Value
    }

    $organizedData = @{}
    foreach ($entry in $configHashtable.Keys) {
        $entryInfo = $configHashtable[$entry]
        $entryObject = [PSCustomObject]@{
            Name               = $entry
            Category           = if ($entryInfo.Category) { $entryInfo.Category } elseif ($entryInfo.category) { $entryInfo.category } else { "General" }
            Content            = $entryInfo.Content
            Panel              = if ($entryInfo.Panel) { [string]$entryInfo.Panel } elseif ($entryInfo.panel) { [string]$entryInfo.panel } else { "0" }
            Link               = if ($entryInfo.link) { $entryInfo.link } else { $entryInfo.Link }
            Description        = if ($entryInfo.description) { $entryInfo.description } else { $entryInfo.Description }
            Type               = if ($entryInfo.type) { $entryInfo.type } else { $entryInfo.Type }
            ComboItems         = $entryInfo.ComboItems
            ComboDescriptions  = $entryInfo.ComboDescriptions
            Registry           = $entryInfo.registry
            Service            = $entryInfo.service
            Checked            = $entryInfo.Checked
            Order              = $entryInfo.Order
            ButtonWidth        = $entryInfo.ButtonWidth
            GroupName          = $entryInfo.GroupName
            MinBuild           = $entryInfo.MinBuild
            MaxBuild           = $entryInfo.MaxBuild
            SupportedEditions  = $entryInfo.SupportedEditions
            ExcludedEditions   = $entryInfo.ExcludedEditions
            RequiredChassis    = $entryInfo.RequiredChassis
            RequiredCpuVendors = $entryInfo.RequiredCpuVendors
            RequiredGpuVendors = $entryInfo.RequiredGpuVendors
            ExcludedCpuTraits  = $entryInfo.ExcludedCpuTraits
            MaxRamGB           = $entryInfo.MaxRamGB
            RequiresS3         = $entryInfo.RequiresS3
            RequiresS0         = $entryInfo.RequiresS0
            Risk               = $entryInfo.Risk
            RiskLevel          = if ($entryInfo.RiskLevel) { $entryInfo.RiskLevel } else { $entryInfo.Risk }
            RequiresReboot     = $entryInfo.RequiresReboot
            ImpactLabel        = $entryInfo.ImpactLabel
            TechnicalTarget    = $entryInfo.TechnicalTarget
            Reversible         = $entryInfo.Reversible
            Protected          = $entryInfo.Protected
        }

        if (-not $organizedData.ContainsKey($entryObject.Panel)) {
            $organizedData[$entryObject.Panel] = @{}
        }
        if (-not $organizedData[$entryObject.Panel].ContainsKey($entryObject.Category)) {
            $organizedData[$entryObject.Panel][$entryObject.Category] = [System.Collections.Generic.List[object]]::new()
        }
        [void]$organizedData[$entryObject.Panel][$entryObject.Category].Add($entryObject)
    }

    return @{
        ConfigHashtable = $configHashtable
        OrganizedData   = $organizedData
    }
}

function Get-KaanUiEntrySortTuple {
    <#
    .SYNOPSIS
        Computes a deterministic sort rank (type priority, optional numeric order) for UI entries.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Entry,
        [switch]$SortByOrder
    )

    $typeRank = switch ($Entry.Type) {
        'Button'   { 1 }
        'Combobox' { 2 }
        'Note'     { 3 }
        default    { 0 }
    }
    $entryOrder = 0
    if ($SortByOrder -and -not [int]::TryParse([string]$Entry.Order, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$entryOrder)) {
        $entryOrder = 9999
    }
    return [PSCustomObject]@{
        TypeRank = $typeRank
        Order    = $entryOrder
        Content  = [string]$Entry.Content
    }
}

function Get-KaanUiRiskBadgeStyle {
    <#
    .SYNOPSIS
        Maps tweak Risk/RiskLevel and condition-lock flags to badge text, color token, and tooltip.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$RiskLevel = '',
        [switch]$IsConditionBlocked,
        [string]$BlockedReason = ''
    )

    if ($IsConditionBlocked) {
        return [PSCustomObject]@{
            Text    = 'Kilitli'
            Color   = '#64748B'
            Tooltip = if (-not [string]::IsNullOrWhiteSpace($BlockedReason)) { $BlockedReason } else { 'Bu sistem kosulunda uygulanamaz.' }
        }
    }

    $norm = if ($null -ne $RiskLevel) { $RiskLevel.Trim().ToLowerInvariant() } else { '' }
    switch ($norm) {
        'safe' {
            return [PSCustomObject]@{ Text = 'Guvenli'; Color = '#10B981'; Tooltip = 'Dusuk riskli, geri alinabilir ayar.' }
        }
        'moderate' {
            return [PSCustomObject]@{ Text = 'Orta'; Color = '#F59E0B'; Tooltip = 'Davranis degisikligi icerir; yedekten geri alinabilir.' }
        }
        'caution' {
            return [PSCustomObject]@{ Text = 'Orta'; Color = '#F59E0B'; Tooltip = 'Davranis degisikligi icerir; yedekten geri alinabilir.' }
        }
        'advanced' {
            return [PSCustomObject]@{ Text = 'Gelismis'; Color = '#EF4444'; Tooltip = 'Ileri duzey sistem ayari; dikkatle uygulayin.' }
        }
        'irreversible' {
            return [PSCustomObject]@{ Text = 'Kalici'; Color = '#DC2626'; Tooltip = 'Geri alinamaz veya tam geri donus garanti degildir.' }
        }
        default {
            return [PSCustomObject]@{ Text = 'Standart'; Color = '#38BDF8'; Tooltip = 'Standart yapilandirma ayari.' }
        }
    }
}

function Get-KaanButtonDryRunPlan {
    <#
    .SYNOPSIS
        Resolves the human-readable Turkish DryRun action preview string for a WinUtil button name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Button,
        [object]$SyncState = $null
    )

    $selectedApps   = if ($null -ne $SyncState -and $null -ne $SyncState['selectedApps']) { @($SyncState['selectedApps']) } else { @() }
    $selectedTweaks = if ($null -ne $SyncState -and $null -ne $SyncState['selectedTweaks']) { @($SyncState['selectedTweaks']) } else { @() }
    $selectedAppx   = if ($null -ne $SyncState -and $null -ne $SyncState['selectedAppx']) { @($SyncState['selectedAppx']) } else { @() }
    $pkgManager     = if ($null -ne $SyncState -and $null -ne $SyncState['preferences']) { [string]$SyncState['preferences'].packagemanager } else { '' }

    $plans = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $plans['WPFInstall']             = 'kurulacak uygulamalar: ' + ($selectedApps -join ', ')
    $plans['WPFUninstall']           = 'kaldirilacak uygulamalar: ' + ($selectedApps -join ', ')
    $plans['WPFInstallUpgrade']      = "yuklu tum paketler guncellenecek ($pkgManager)"
    $plans['WPFTweaksbutton']        = 'uygulanacak ayarlar: ' + ($selectedTweaks -join ', ')
    $plans['WPFUndoall']             = 'geri alinacak ayarlar: ' + ($selectedTweaks -join ', ')
    $plans['WPFRestoreTweakBackup']  = 'son ayar yedegi geri yuklenecek'
    $plans['WPFAddUltPerf']          = 'Nihai Performans guc plani eklenecek'
    $plans['WPFRemoveUltPerf']       = 'Nihai Performans oncesindeki guc planina donulecek'
    $plans['WPFUpdatesdefault']      = 'Windows Update varsayilanlari geri yuklenecek'
    $plans['WPFUpdatesdisable']      = 'Windows Update kapatilacak'
    $plans['WPFUpdatessecurity']     = 'onerilen Windows Update ayarlari uygulanacak'
    $plans['WPFInstallSelectedAppx'] = 'kurulacak AppX paketleri: ' + ($selectedAppx -join ', ')
    $plans['WPFRemoveSelectedAppx']  = 'kaldirilacak AppX paketleri: ' + ($selectedAppx -join ', ')

    $planText = $null
    if ($plans.TryGetValue($Button, [ref]$planText)) {
        return $planText
    }
    return $null
}
