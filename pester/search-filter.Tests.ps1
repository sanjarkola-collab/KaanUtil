#===========================================================================
# Tests - Search and Filter Helpers
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    if (-not ("Windows.Visibility" -as [type])) {
        Add-Type @"
namespace Windows
{
    public enum Visibility
    {
        Visible,
        Collapsed
    }
}
"@
    }

    if (-not ("System.Windows.Controls.CheckBox" -as [type])) {
        Add-Type @"
namespace System.Windows.Controls
{
    public class CheckBox
    {
        public object Content { get; set; }
        public object ToolTip { get; set; }
        public object Tag { get; set; }
        public object Visibility { get; set; }
        public bool? IsChecked { get; set; }
    }

    public class Label
    {
        public object Content { get; set; }
        public object ToolTip { get; set; }
        public object Tag { get; set; }
        public object Visibility { get; set; }
    }

    public class WrapPanel
    {
        public object Visibility { get; set; }
    }

    public class StackPanel
    {
        public System.Collections.ArrayList Children { get; private set; }
        public object Visibility { get; set; }
        public object Tag { get; set; }

        public StackPanel()
        {
            Children = new System.Collections.ArrayList();
        }
    }
}
"@
    }

    if (-not ("Windows.Controls.Border" -as [type])) {
        Add-Type @"
namespace Windows.Controls
{
    public class Border
    {
        public object Child { get; set; }
        public object Visibility { get; set; }
    }

    public class DockPanel
    {
        public System.Collections.ArrayList Children { get; private set; }
        public object Visibility { get; set; }

        public DockPanel()
        {
            Children = new System.Collections.ArrayList();
        }
    }

    public class StackPanel
    {
        public System.Collections.ArrayList Children { get; private set; }
        public object Visibility { get; set; }
        public object Tag { get; set; }

        public StackPanel()
        {
            Children = new System.Collections.ArrayList();
        }
    }

    public class ItemsControl
    {
        public System.Collections.ArrayList Items { get; private set; }
        public object Visibility { get; set; }

        public ItemsControl()
        {
            Items = new System.Collections.ArrayList();
        }
    }

    public class Label
    {
        public object Content { get; set; }
        public object ToolTip { get; set; }
        public object Visibility { get; set; }
    }

    public class CheckBox
    {
        public object Content { get; set; }
        public object ToolTip { get; set; }
        public object Visibility { get; set; }
    }
}
"@
    }

    # The tweak search tells buttons and combo boxes apart by type name only; these stay out of the
    # Windows.Controls namespace, where PowerShell could resolve a name to the real WPF control
    if (-not ("KaanSearchFakes.ToggleButton" -as [type])) {
        Add-Type @"
namespace KaanSearchFakes
{
    public class Button
    {
        public object Content { get; set; }
        public object ToolTip { get; set; }
        public object Visibility { get; set; }
    }

    public class ToggleButton
    {
        public object Content { get; set; }
        public object ToolTip { get; set; }
        public object Visibility { get; set; }
    }

    public class ComboBox
    {
        public object Visibility { get; set; }
    }
}
"@
    }

    . (Join-Path $script:repoRoot "functions\private\Find-AppsByNameOrDescription.ps1")
    . (Join-Path $script:repoRoot "functions\private\Find-TweaksByNameOrDescription.ps1")
    . (Join-Path $script:repoRoot "functions\private\ConvertTo-WinUtilSearchKey.ps1")

    function script:New-WinUtilSearchCollection {
        return ,[System.Collections.ArrayList]::new()
    }

    function script:New-WinUtilAppSearchItem {
        param([string]$Tag)

        [pscustomobject]@{
            Tag = $Tag
            Visibility = [Windows.Visibility]::Visible
        }
    }

    function script:New-WinUtilAppCategory {
        param(
            [string]$Label,
            [object[]]$Items
        )

        $labelControl = [pscustomobject]@{
            Content = $Label
            Visibility = [Windows.Visibility]::Visible
        }
        $wrapPanel = [pscustomobject]@{
            Children = New-WinUtilSearchCollection
            Visibility = [Windows.Visibility]::Visible
        }

        foreach ($item in $Items) {
            $null = $wrapPanel.Children.Add($item)
        }

        $children = New-WinUtilSearchCollection
        $null = $children.Add($labelControl)
        $null = $children.Add($wrapPanel)

        [pscustomobject]@{
            Children = $children
            Visibility = [Windows.Visibility]::Visible
        }
    }

    function script:New-WinUtilAppSearchContext {
        param([object[]]$Categories)

        $items = New-WinUtilSearchCollection
        foreach ($category in $Categories) {
            $null = $items.Add($category)
        }

        $script:sync = [Hashtable]::Synchronized(@{
            ItemsControl = [pscustomobject]@{
                Items = $items
            }
            configs = @{
                applicationsHashtable = @{
                    WPFInstallBrowser = [pscustomobject]@{
                        Content = "Firefox"
                        Description = "Fast private browser"
                        Category = "Browsers"
                    }
                    WPFInstallMedia = [pscustomobject]@{
                        Content = "VLC"
                        Description = "Media player"
                        Category = "Multimedia Tools"
                    }
                    WPFInstallLiteral = [pscustomobject]@{
                        Content = "Tool [abc]"
                        Description = "Literal wildcard sample"
                        Category = "Utilities"
                    }
                    WPFInstallEditor = [pscustomobject]@{
                        Content = "Code Editor"
                        Description = "Text editing"
                        Category = "Development"
                    }
                    WPFInstallPowerToys = [pscustomobject]@{
                        Content = "PowerToys"
                        Description = "A collection of system utilities"
                        Category = "Microsoft Tools"
                    }
                }
            }
        })
        Set-Variable -Name 'sync' -Scope Global -Value ($script:sync)
    }

    function script:New-WinUtilFakeSearchForm {
        param(
            $TweaksPanel,
            $AppxPanel
        )

        $form = [pscustomobject]@{
            tweakspanel = $TweaksPanel
            appxpanel = $AppxPanel
        }
        $form | Add-Member -MemberType ScriptMethod -Name FindName -Value {
            param($name)

            return $this.$name
        }

        $form
    }

    function script:New-WinUtilTweakLabelItem {
        param(
            [string]$Content,
            [string]$ToolTip = ""
        )

        $item = [Windows.Controls.DockPanel]::new()
        $checkbox = [Windows.Controls.CheckBox]::new()
        $label = [Windows.Controls.Label]::new()
        $label.Content = $Content
        $label.ToolTip = $ToolTip
        $null = $item.Children.Add($checkbox)
        $null = $item.Children.Add($label)
        $item.Visibility = [Windows.Visibility]::Visible
        $item
    }

    function script:New-WinUtilTweakCheckboxItem {
        param(
            [string]$Content,
            [string]$ToolTip = ""
        )

        $item = [Windows.Controls.StackPanel]::new()
        $checkbox = [Windows.Controls.CheckBox]::new()
        $checkbox.Content = $Content
        $checkbox.ToolTip = $ToolTip
        $null = $item.Children.Add($checkbox)
        $item.Visibility = [Windows.Visibility]::Visible
        $item
    }

    function script:New-WinUtilTweakCategory {
        param(
            [string]$Label,
            [object[]]$Items
        )

        $categoryLabel = [Windows.Controls.Label]::new()
        $categoryLabel.Content = $Label
        $categoryLabel.Visibility = [Windows.Visibility]::Visible

        $itemsControl = [Windows.Controls.ItemsControl]::new()
        $null = $itemsControl.Items.Add($categoryLabel)
        foreach ($item in $Items) {
            $null = $itemsControl.Items.Add($item)
        }

        $dockPanel = [Windows.Controls.DockPanel]::new()
        $null = $dockPanel.Children.Add($itemsControl)

        $border = [Windows.Controls.Border]::new()
        $border.Child = $dockPanel
        $border.Visibility = [Windows.Visibility]::Visible

        [pscustomobject]@{
            Border = $border
            Label = $categoryLabel
            ItemsControl = $itemsControl
        }
    }

    function script:New-WinUtilTweakPanel {
        param([object[]]$Categories)

        $panel = [pscustomobject]@{
            Children = New-WinUtilSearchCollection
        }

        foreach ($category in $Categories) {
            $null = $panel.Children.Add($category.Border)
        }

        $panel
    }

    function script:New-WinUtilTweakSearchContext {
        param(
            $TweaksPanel,
            $AppxPanel = $null,
            [string]$CurrentTab = "Tweaks"
        )

        $script:sync = [Hashtable]::Synchronized(@{
            currentTab = $CurrentTab
            Form = New-WinUtilFakeSearchForm -TweaksPanel $TweaksPanel -AppxPanel $AppxPanel
        })
        Set-Variable -Name 'sync' -Scope Global -Value ($script:sync)
    }

    function script:Remove-WinUtilSearchGlobals {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }
}

Describe "Find-AppsByNameOrDescription" {
    AfterEach {
        Remove-WinUtilSearchGlobals
    }

    It "restores app visibility and respects collapsed category state for empty search" {
        $browserItem = New-WinUtilAppSearchItem -Tag "WPFInstallBrowser"
        $mediaItem = New-WinUtilAppSearchItem -Tag "WPFInstallMedia"
        $browserItem.Visibility = [Windows.Visibility]::Collapsed
        $mediaItem.Visibility = [Windows.Visibility]::Collapsed

        $collapsedCategory = New-WinUtilAppCategory -Label "+ Browsers" -Items @($browserItem)
        $expandedCategory = New-WinUtilAppCategory -Label "- Media" -Items @($mediaItem)
        $collapsedCategory.Children[1].Visibility = [Windows.Visibility]::Collapsed
        $expandedCategory.Children[1].Visibility = [Windows.Visibility]::Collapsed
        New-WinUtilAppSearchContext -Categories @($collapsedCategory, $expandedCategory)

        Find-AppsByNameOrDescription -SearchString ""

        $collapsedCategory.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $collapsedCategory.Children[0].Visibility | Should -Be ([Windows.Visibility]::Visible)
        $collapsedCategory.Children[1].Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $browserItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $expandedCategory.Children[1].Visibility | Should -Be ([Windows.Visibility]::Visible)
        $mediaItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "shows matching apps by description and hides categories without matches" {
        $browserItem = New-WinUtilAppSearchItem -Tag "WPFInstallBrowser"
        $mediaItem = New-WinUtilAppSearchItem -Tag "WPFInstallMedia"
        $editorItem = New-WinUtilAppSearchItem -Tag "WPFInstallEditor"
        $browserCategory = New-WinUtilAppCategory -Label "+ Browsers" -Items @($browserItem, $mediaItem)
        $editorCategory = New-WinUtilAppCategory -Label "- Editors" -Items @($editorItem)
        New-WinUtilAppSearchContext -Categories @($browserCategory, $editorCategory)

        Find-AppsByNameOrDescription -SearchString "private"

        $browserCategory.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $browserCategory.Children[0].Content | Should -Be "$([char]0x25BE) Browsers"
        $browserCategory.Children[1].Visibility | Should -Be ([Windows.Visibility]::Visible)
        $browserItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $mediaItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $editorCategory.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $editorItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "matches apps by preset key" {
        $browserItem = New-WinUtilAppSearchItem -Tag "WPFInstallBrowser"
        $mediaItem = New-WinUtilAppSearchItem -Tag "WPFInstallMedia"
        $category = New-WinUtilAppCategory -Label "- Browsers" -Items @($browserItem, $mediaItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -SearchString "WPFInstallBrowser"

        $browserItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $mediaItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $category.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "treats wildcard characters as literal app search text" {
        $literalItem = New-WinUtilAppSearchItem -Tag "WPFInstallLiteral"
        $mediaItem = New-WinUtilAppSearchItem -Tag "WPFInstallMedia"
        $category = New-WinUtilAppCategory -Label "- Tools" -Items @($literalItem, $mediaItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -SearchString "[abc]"

        $literalItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $mediaItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $category.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "filters category chips by exact application category" {
        $utilityItem = New-WinUtilAppSearchItem -Tag "WPFInstallLiteral"
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $category = New-WinUtilAppCategory -Label "- Tools" -Items @($utilityItem, $powerToysItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -Categories @("Utilities")

        $utilityItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $powerToysItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $category.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "shows apps from every selected category when several chips are active" {
        $utilityItem = New-WinUtilAppSearchItem -Tag "WPFInstallLiteral"
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $browserItem = New-WinUtilAppSearchItem -Tag "WPFInstallBrowser"
        $category = New-WinUtilAppCategory -Label "- Tools" -Items @($utilityItem, $powerToysItem, $browserItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -Categories @("Utilities", "Microsoft Tools")

        $utilityItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $powerToysItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $browserItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "applies the search text and the category filter together" {
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $literalItem = New-WinUtilAppSearchItem -Tag "WPFInstallLiteral"
        $category = New-WinUtilAppCategory -Label "- Tools" -Items @($powerToysItem, $literalItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -SearchString "PowerToys" -Categories @("Microsoft Tools")

        $powerToysItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $literalItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "hides a category when the search text matches nothing inside the selected categories" {
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $category = New-WinUtilAppCategory -Label "- Tools" -Items @($powerToysItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -SearchString "Firefox" -Categories @("Microsoft Tools")

        $powerToysItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $category.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "expands a collapsed category that has matches for the selected filter" {
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $category = New-WinUtilAppCategory -Label "+ Tools" -Items @($powerToysItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -Categories @("Microsoft Tools")

        $category.Children[0].Content | Should -Be "$([char]0x25BE) Tools"
        $category.Children[1].Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "re-collapses a category it expanded once the filter is cleared" {
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $category = New-WinUtilAppCategory -Label "+ Tools" -Items @($powerToysItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -Categories @("Microsoft Tools")
        $category.Children[0].Content | Should -Be "$([char]0x25BE) Tools"

        Find-AppsByNameOrDescription -SearchString ""

        $category.Children[0].Content | Should -Be "$([char]0x25B8) Tools"
        $category.Children[1].Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "leaves a category the user had expanded alone when the filter is cleared" {
        $powerToysItem = New-WinUtilAppSearchItem -Tag "WPFInstallPowerToys"
        $category = New-WinUtilAppCategory -Label "- Tools" -Items @($powerToysItem)
        New-WinUtilAppSearchContext -Categories @($category)

        Find-AppsByNameOrDescription -Categories @("Microsoft Tools")
        Find-AppsByNameOrDescription -SearchString ""

        $category.Children[0].Content | Should -Be "- Tools"
        $category.Children[1].Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "filters only the category -OnlyCategory names and leaves the others as they were" {
        $browserItem = New-WinUtilAppSearchItem -Tag "WPFInstallBrowser"
        $mediaItem = New-WinUtilAppSearchItem -Tag "WPFInstallMedia"
        $browserCategory = New-WinUtilAppCategory -Label "+ Browsers" -Items @($browserItem)
        $mediaCategory = New-WinUtilAppCategory -Label "- Media" -Items @($mediaItem)
        $browserCategory.Children[0] | Add-Member -NotePropertyName Tag -NotePropertyValue "Browsers"
        $mediaCategory.Children[0] | Add-Member -NotePropertyName Tag -NotePropertyValue "Media"
        New-WinUtilAppSearchContext -Categories @($browserCategory, $mediaCategory)

        # "private" matches only the browser; a full pass would hide the media category
        Find-AppsByNameOrDescription -SearchString "private" -OnlyCategory "Browsers"

        $browserCategory.Children[0].Content | Should -Be "$([char]0x25BE) Browsers"
        $browserItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $mediaCategory.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $mediaItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "ends where a full pass ends when every category is filtered on its own" {
        $build = {
            $items = @(
                (New-WinUtilAppSearchItem -Tag "WPFInstallBrowser"),
                (New-WinUtilAppSearchItem -Tag "WPFInstallMedia"),
                (New-WinUtilAppSearchItem -Tag "WPFInstallEditor")
            )
            $categories = @(
                (New-WinUtilAppCategory -Label "+ Browsers" -Items @($items[0], $items[1])),
                (New-WinUtilAppCategory -Label "- Editors" -Items @($items[2]))
            )
            $categories[0].Children[0] | Add-Member -NotePropertyName Tag -NotePropertyValue "Browsers"
            $categories[1].Children[0] | Add-Member -NotePropertyName Tag -NotePropertyValue "Editors"
            New-WinUtilAppSearchContext -Categories $categories
            , @($categories + $items)
        }
        $state = { param($nodes) @($nodes | ForEach-Object { "{0}|{1}" -f $_.Visibility, $(if ($_.Children) { $_.Children[0].Content } else { '' }) }) -join ';' }

        $full = & $build
        Find-AppsByNameOrDescription -SearchString "private"
        $fullState = & $state $full
        $fullExpanded = @($sync.AppCategoryAutoExpanded.Keys | Sort-Object) -join ','
        Remove-WinUtilSearchGlobals

        $each = & $build
        foreach ($name in "Browsers", "Editors") { Find-AppsByNameOrDescription -SearchString "private" -OnlyCategory $name }

        & $state $each | Should -Be $fullState
        (@($sync.AppCategoryAutoExpanded.Keys | Sort-Object) -join ',') | Should -Be $fullExpanded
    }
}

Describe "Find-TweaksByNameOrDescription" {
    AfterEach {
        Remove-WinUtilSearchGlobals
    }

    It "restores category labels and tweak item visibility for empty search" {
        $labelItem = New-WinUtilTweakLabelItem -Content "Disable Telemetry" -ToolTip "Stop tracking"
        $stackItem = New-WinUtilTweakCheckboxItem -Content "Show Extensions" -ToolTip "File extension display"
        $category = New-WinUtilTweakCategory -Label "+ Privacy" -Items @($labelItem, $stackItem)
        $labelItem.Visibility = [Windows.Visibility]::Collapsed
        $stackItem.Visibility = [Windows.Visibility]::Collapsed
        $category.Label.Visibility = [Windows.Visibility]::Collapsed
        $category.Border.Visibility = [Windows.Visibility]::Collapsed
        $panel = New-WinUtilTweakPanel -Categories @($category)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        Find-TweaksByNameOrDescription -SearchString ""

        $category.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $category.Label.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $labelItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $stackItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "shows tweak matches by label tooltip and checkbox content" {
        $telemetryItem = New-WinUtilTweakLabelItem -Content "Disable Telemetry" -ToolTip "Stop tracking"
        $extensionsItem = New-WinUtilTweakCheckboxItem -Content "Show Extensions" -ToolTip "File extension display"
        $nonMatchItem = New-WinUtilTweakLabelItem -Content "Enable NumLock" -ToolTip "Keyboard setting"
        $category = New-WinUtilTweakCategory -Label "+ Privacy" -Items @($telemetryItem, $extensionsItem, $nonMatchItem)
        $panel = New-WinUtilTweakPanel -Categories @($category)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        Find-TweaksByNameOrDescription -SearchString "tracking"

        $category.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $category.Label.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $category.Label.Content | Should -Be "- Privacy"
        $telemetryItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $extensionsItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $nonMatchItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)

        Find-TweaksByNameOrDescription -SearchString "Show Extensions"

        $telemetryItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $extensionsItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $nonMatchItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "finds a combo box row by its label and a button by its text" {
        $comboRow = [Windows.Controls.StackPanel]::new()
        $comboLabel = [Windows.Controls.Label]::new()
        $comboLabel.Content = "DNS - Ayarla"
        $null = $comboRow.Children.Add($comboLabel)
        # Once an earlier test file has loaded WPF, [Windows.Controls.StackPanel] is the real panel,
        # whose Children only take a UIElement
        $comboType = if ($comboRow.Children -is [System.Collections.ArrayList]) { [KaanSearchFakes.ComboBox] } else { [System.Windows.Controls.ComboBox] }
        $null = $comboRow.Children.Add($comboType::new())
        $comboRow.Visibility = [Windows.Visibility]::Visible
        $dnsCategory = New-WinUtilTweakCategory -Label "+ DNS" -Items @($comboRow)

        $addPlan = [KaanSearchFakes.Button]::new()
        $addPlan.Content = "Nihai Performans Planini Ekle"
        $addPlan.Visibility = [Windows.Visibility]::Visible
        $toggle = [KaanSearchFakes.ToggleButton]::new()
        $toggle.Content = "Oyun Modu"
        $toggle.Visibility = [Windows.Visibility]::Visible
        $powerCategory = New-WinUtilTweakCategory -Label "+ Performans" -Items @($addPlan, $toggle)

        $panel = New-WinUtilTweakPanel -Categories @($dnsCategory, $powerCategory)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        Find-TweaksByNameOrDescription -SearchString "dns"

        $comboRow.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $dnsCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $powerCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Collapsed)

        Find-TweaksByNameOrDescription -SearchString "nihai"

        $addPlan.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $toggle.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $powerCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $dnsCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "hides tweak category panels when no items match" {
        $item = New-WinUtilTweakLabelItem -Content "Disable Telemetry" -ToolTip "Stop tracking"
        $category = New-WinUtilTweakCategory -Label "- Privacy" -Items @($item)
        $panel = New-WinUtilTweakPanel -Categories @($category)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        Find-TweaksByNameOrDescription -SearchString "not-present"

        $category.Border.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $category.Label.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $item.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
    }

    It "matches Turkish letters however they are typed" {
        # A label with Turkish letters ("Gorev Cubugu" spelled properly) and one in plain ASCII
        $taskbarItem = New-WinUtilTweakCheckboxItem -Content "G$([char]0x00F6)rev $([char]0x00C7)ubu$([char]0x011F)u Simgesi" -ToolTip "Taskbar"
        $asciiItem = New-WinUtilTweakCheckboxItem -Content "Gizli Dosyalari Goster" -ToolTip "Explorer"
        $category = New-WinUtilTweakCategory -Label "- Tercihler" -Items @($taskbarItem, $asciiItem)
        $panel = New-WinUtilTweakPanel -Categories @($category)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        Find-TweaksByNameOrDescription -SearchString "gorev cubugu"

        $taskbarItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $asciiItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)

        # Typed on a Turkish keyboard (dotless i, capital O umlaut) against the ASCII label
        Find-TweaksByNameOrDescription -SearchString "dosyalar$([char]0x0131) G$([char]0x00D6)STER"

        $taskbarItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $asciiItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "searches the AppX panel when AppX is the current tab" {
        $tweakItem = New-WinUtilTweakLabelItem -Content "Disable Telemetry" -ToolTip "Stop tracking"
        $appxItem = New-WinUtilTweakCheckboxItem -Content "Xbox Overlay" -ToolTip "Gaming overlay package"
        $tweakCategory = New-WinUtilTweakCategory -Label "- Privacy" -Items @($tweakItem)
        $appxCategory = New-WinUtilTweakCategory -Label "+ AppX" -Items @($appxItem)
        $tweakPanel = New-WinUtilTweakPanel -Categories @($tweakCategory)
        $appxPanel = New-WinUtilTweakPanel -Categories @($appxCategory)
        New-WinUtilTweakSearchContext -TweaksPanel $tweakPanel -AppxPanel $appxPanel -CurrentTab "AppX"

        Find-TweaksByNameOrDescription -SearchString "overlay"

        $appxCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $appxCategory.Label.Content | Should -Be "- AppX"
        $appxItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $tweakCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $tweakItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "shows only the matching section label inside a multi-category column" {
        $sec1Label = [Windows.Controls.Label]::new()
        $sec1Label.Content = "Temel Ayarlar"
        $sec1Item = New-WinUtilTweakCheckboxItem -Content "Telemetri Kapat" -ToolTip "Gizlilik"
        $sec2Label = [Windows.Controls.Label]::new()
        $sec2Label.Content = "Gelismis Ayarlar"
        $sec2Item = New-WinUtilTweakCheckboxItem -Content "OneDrive Kaldir" -ToolTip "Depolama"

        $multiStack = [Windows.Controls.StackPanel]::new()
        foreach ($el in @($sec1Label, $sec1Item, $sec2Label, $sec2Item)) {
            $null = $multiStack.Children.Add($el)
        }
        $dock = [Windows.Controls.DockPanel]::new()
        $null = $dock.Children.Add($multiStack)
        $border = [Windows.Controls.Border]::new()
        $border.Child = $dock
        $panel = [Windows.Controls.StackPanel]::new()
        $null = $panel.Children.Add($border)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        # Match only section 1 -> section 1 label visible, section 2 label MUST stay collapsed
        Find-TweaksByNameOrDescription -SearchString "Telemetri"
        $border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $sec1Label.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $sec1Item.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $sec2Label.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $sec2Item.Visibility | Should -Be ([Windows.Visibility]::Collapsed)

        # Match only section 2 -> section 1 label collapsed, section 2 label visible
        Find-TweaksByNameOrDescription -SearchString "OneDrive"
        $border.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $sec1Label.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $sec1Item.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        $sec2Label.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $sec2Item.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "matches ComboBox item labels during search" {
        $comboRow = [Windows.Controls.StackPanel]::new()
        $comboLabel = [Windows.Controls.Label]::new()
        $comboLabel.Content = "DNS"
        $null = $comboRow.Children.Add($comboLabel)
        $cb = [System.Windows.Controls.ComboBox]::new()
        $cbItem = [System.Windows.Controls.ComboBoxItem]::new()
        $cbItem.Content = "Cloudflare"
        [void]$cb.Items.Add($cbItem)
        $null = $comboRow.Children.Add($cb)
        $comboRow.Visibility = [Windows.Visibility]::Visible
        $dnsCategory = New-WinUtilTweakCategory -Label "+ DNS" -Items @($comboRow)
        $panel = New-WinUtilTweakPanel -Categories @($dnsCategory)
        New-WinUtilTweakSearchContext -TweaksPanel $panel

        Find-TweaksByNameOrDescription -SearchString "Cloudflare"
        $comboRow.Visibility | Should -Be ([Windows.Visibility]::Visible)
        $dnsCategory.Border.Visibility | Should -Be ([Windows.Visibility]::Visible)
    }

    It "hides non-matching Note TextBlock items during search and restores them on clear" {
        # Ensure WPF TextBlock is loaded before constructing a real TextBlock
        $realTbType = 'System.Windows.Controls.TextBlock' -as [type]
        if ($null -eq $realTbType) {
            Add-Type -AssemblyName PresentationFramework -ErrorAction SilentlyContinue
            $realTbType = 'System.Windows.Controls.TextBlock' -as [type]
        }
        if ($null -ne $realTbType) {
            $tb = New-Object System.Windows.Controls.TextBlock
            $tb.Text = "FOSS bilgi notu"
            $tb.Visibility = [Windows.Visibility]::Visible
            $cbItem = New-WinUtilTweakCheckboxItem -Content "Telemetri Kapat" -ToolTip "Gizlilik"
            $cat = New-WinUtilTweakCategory -Label "+ Test" -Items @($cbItem, $tb)
            $panel = New-WinUtilTweakPanel -Categories @($cat)
            New-WinUtilTweakSearchContext -TweaksPanel $panel

            Find-TweaksByNameOrDescription -SearchString "Telemetri"
            $cbItem.Visibility | Should -Be ([Windows.Visibility]::Visible)
            $tb.Visibility | Should -Be ([Windows.Visibility]::Collapsed)

            Find-TweaksByNameOrDescription -SearchString "FOSS"
            $cbItem.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
            $tb.Visibility | Should -Be ([Windows.Visibility]::Visible)

            Find-TweaksByNameOrDescription -SearchString ""
            $tb.Visibility | Should -Be ([Windows.Visibility]::Visible)
        }
    }
}
