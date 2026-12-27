#===========================================================================
# Tests - Preferences and Themes
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    # Theme application sets Thickness, CornerRadius and GridLength resources, so the real WPF
    # types have to be loaded here rather than left to whichever other test file happened to
    # load them first
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase

    if (-not ("Windows.Media.SolidColorBrush" -as [type])) {
        Add-Type @"
namespace Windows.Media
{
    public class SolidColorBrush
    {
        public object Value { get; private set; }

        public SolidColorBrush(object value)
        {
            Value = value;
        }

        public override string ToString()
        {
            return Value == null ? "" : Value.ToString();
        }
    }

    public struct Color
    {
        public byte R;
        public byte G;
        public byte B;

        public static Color FromRgb(byte r, byte g, byte b)
        {
            return new Color { R = r, G = g, B = b };
        }

        public override string ToString()
        {
            return string.Format("#{0:X2}{1:X2}{2:X2}", R, G, B);
        }
    }

    public class FontFamily
    {
        public string Value { get; private set; }

        public FontFamily(string value)
        {
            Value = value;
        }

        public override string ToString()
        {
            return Value;
        }
    }
}

namespace System.Windows
{
    public class CornerRadius
    {
        public double Value { get; private set; }

        public CornerRadius(double value)
        {
            Value = value;
        }

        public override string ToString()
        {
            return Value.ToString();
        }
    }

    public class GridLength
    {
        public double Value { get; private set; }

        public GridLength(double value)
        {
            Value = value;
        }

        public override string ToString()
        {
            return Value.ToString();
        }
    }

    public class Thickness
    {
        public double Left { get; private set; }
        public double Top { get; private set; }
        public double Right { get; private set; }
        public double Bottom { get; private set; }

        public Thickness(double uniformLength)
        {
            Left = uniformLength;
            Top = uniformLength;
            Right = uniformLength;
            Bottom = uniformLength;
        }

        public Thickness(double horizontal, double vertical)
        {
            Left = horizontal;
            Top = vertical;
            Right = horizontal;
            Bottom = vertical;
        }

        public Thickness(double left, double top, double right, double bottom)
        {
            Left = left;
            Top = top;
            Right = right;
            Bottom = bottom;
        }

        public override string ToString()
        {
            return string.Format("{0},{1},{2},{3}", Left, Top, Right, Bottom);
        }
    }
}
"@
    }

    . (Join-Path $script:repoRoot "functions\private\Invoke-WinutilThemeChange.ps1")

    function Test-WinUtilUIAlive { $null -ne $sync.Form -and $null -ne $sync.Form.Dispatcher }


    function Get-WinUtilToggleStatus {
        param($ToggleName, [switch]$BypassCache)
        $null = $ToggleName, $BypassCache
        return $false
    }

    function script:New-WinUtilPreferencesTestRoot {
        $testRoot = Join-Path ([IO.Path]::GetTempPath()) "WinUtilPreferences_$([guid]::NewGuid())"
        New-Item -Path $testRoot -ItemType Directory -Force | Out-Null
        $testRoot
    }

    function script:New-WinUtilFakeThemeForm {
        $themeButton = [pscustomobject]@{
            Content = $null
            ToolTip = $null
        }

        $form = [pscustomobject]@{
            Resources = @{}
            ThemeButton = $themeButton
        }
        $form | Add-Member -MemberType ScriptMethod -Name FindName -Value {
            param($name)

            if ($name -eq "ThemeButton") {
                return $this.ThemeButton
            }

            return $null
        }

        $form
    }

    function script:New-WinUtilPreferenceSync {
        param(
            [hashtable]$Preferences = @{}
        )

        $script:sync = [Hashtable]::Synchronized(@{
            preferences = $Preferences
            configs = @{
                themes = Get-Content -Path (Join-Path $script:repoRoot "config\themes.json") -Raw | ConvertFrom-Json
            }
            Form = New-WinUtilFakeThemeForm
        })
        Set-Variable -Name 'sync' -Scope Global -Value ($script:sync)
    }

    function script:Remove-WinUtilPreferenceGlobals {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
        Remove-Variable -Name winutildir -Scope Global -ErrorAction SilentlyContinue
    }
}

Describe "Invoke-WinutilThemeChange" {
    AfterEach {
        if ($script:testRoot -and (Test-Path $script:testRoot)) {
            Remove-Item -Path $script:testRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
        $script:testRoot = $null
        Remove-WinUtilPreferenceGlobals
    }

    It "applies shared and selected theme resources, keeps the preference in memory, and updates the theme button" {
        $script:testRoot = New-WinUtilPreferencesTestRoot
        Set-Variable -Name 'winutildir' -Scope Global -Value ($script:testRoot)
        New-WinUtilPreferenceSync

        Invoke-WinutilThemeChange -theme "Dark"

        $script:sync.preferences.theme | Should -Be "Dark"
        $script:sync.Form.Resources.ContainsKey("FontFamily") | Should -BeTrue
        $script:sync.Form.Resources.ContainsKey("ButtonCornerRadius") | Should -BeTrue
        $script:sync.Form.Resources.ContainsKey("MainBackgroundColor") | Should -BeTrue
        $script:sync.Form.Resources.ContainsKey("CBorderColor") | Should -BeTrue
        $script:sync.Form.ThemeButton.Content | Should -Be ([string][char]0xE708)

        Test-Path -Path (Join-Path $script:testRoot "preferences.ini") | Should -BeFalse
    }

    It "uses the system dark-mode toggle when Auto theme is selected" {
        $script:testRoot = New-WinUtilPreferencesTestRoot
        Set-Variable -Name 'winutildir' -Scope Global -Value ($script:testRoot)
        New-WinUtilPreferenceSync
        Mock Get-WinUtilToggleStatus { return $true }

        Invoke-WinutilThemeChange -theme "Auto"

        # Bypassing the cache is what lets Auto follow a Windows theme change after startup
        Should -Invoke -CommandName Get-WinUtilToggleStatus -Times 1 -Exactly -ParameterFilter {
            $ToggleName -eq "WPFToggleDarkMode" -and $BypassCache
        }
        $script:sync.preferences.theme | Should -Be "Auto"
        $script:sync.Form.Resources.ContainsKey("MainBackgroundColor") | Should -BeTrue
        $script:sync.Form.ThemeButton.Content | Should -Be ([string][char]0xF08C)
    }

    It "applies every custom theme palette, sets the palette icon, and falls back to Auto for unknown themes" {
        New-WinUtilPreferenceSync
        foreach ($customTheme in @("Midnight", "Catppuccin", "Nord", "Emerald", "Obsidian", "Sepia")) {
            Invoke-WinutilThemeChange -theme $customTheme
            $script:sync.preferences.theme | Should -Be $customTheme
            $script:sync.Form.Resources.ContainsKey("MainBackgroundColor") | Should -BeTrue
            $script:sync.Form.Resources.ContainsKey("ShellBackgroundColor") | Should -BeTrue
            $script:sync.Form.ThemeButton.Content | Should -Be ([string][char]0xE790)
        }

        # Case-insensitive resolution works even under tr-TR culture (including LIGHT/DARK/AUTO)
        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            Invoke-WinutilThemeChange -theme "midnight"
            $script:sync.preferences.theme | Should -Be "Midnight"
            Invoke-WinutilThemeChange -theme "LIGHT"
            $script:sync.preferences.theme | Should -BeExactly "Light"
            $script:sync.Form.ThemeButton.Content | Should -Be ([string][char]0xE706)
            $script:sync.Form.ThemeButton.ToolTip | Should -Match 'Açık'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }

        # Unknown theme falls back gracefully to Auto
        Mock Get-WinUtilToggleStatus { return $true }
        Invoke-WinutilThemeChange -theme "NoSuchTheme" -WarningAction SilentlyContinue
        $script:sync.preferences.theme | Should -Be "Auto"
        $script:sync.Form.ThemeButton.Content | Should -Be ([string][char]0xF08C)
    }
}

Describe "Theme configuration" {
    It "contains resources with value shapes consumed by theme application and key parity across all themes" {
        $themes = Get-Content -Path (Join-Path $script:repoRoot "config\themes.json") -Raw | ConvertFrom-Json
        $invalidEntries = [System.Collections.Generic.List[string]]::new()
        $allSections = @($themes.PSObject.Properties.Name)
        $darkKeys = @($themes.Dark.PSObject.Properties.Name | Sort-Object)

        foreach ($themeName in $allSections) {
            if ($themeName -ne "shared") {
                $keys = @($themes.$themeName.PSObject.Properties.Name | Sort-Object)
                $diff = Compare-Object $darkKeys $keys
                if ($diff) {
                    $invalidEntries.Add("$themeName key parity mismatch vs Dark: $($diff.InputObject -join ', ')")
                }
            }
            foreach ($property in $themes.$themeName.PSObject.Properties) {
                if ($property.Name -like "*Color" -and [string]$property.Value -notmatch '^(#[0-9A-Fa-f]{6}|Transparent)$') {
                    $invalidEntries.Add("$themeName.$($property.Name) should be a hex color or Transparent")
                }
                elseif ($property.Name -like "*Radius" -and [string]$property.Value -notmatch '^\d+(\.\d+)?$') {
                    $invalidEntries.Add("$themeName.$($property.Name) should be numeric")
                }
                elseif (($property.Name -like "*Thickness" -or $property.Name -like "*Margin") -and [string]$property.Value -notmatch '^\d+(\.\d+)?(,\d+(\.\d+)?){0,3}$') {
                    $invalidEntries.Add("$themeName.$($property.Name) should be one, two, or four numeric values")
                }
                elseif ($property.Name -like "*RowHeight*" -and [string]$property.Value -notmatch '^\d+(\.\d+)?$') {
                    $invalidEntries.Add("$themeName.$($property.Name) should be numeric")
                }
            }
        }

        if ($invalidEntries.Count -gt 0) {
            throw ($invalidEntries -join "`n")
        }
    }
}

Describe "Get-KaanUiPreference and Save-KaanUiPreference" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Get-KaanUiPreference.ps1")
    }

    BeforeEach {
        $script:prefRoot = Join-Path ([IO.Path]::GetTempPath()) "KaanUiPref_$([guid]::NewGuid())"
        $null = New-Item -Path $script:prefRoot -ItemType Directory -Force
        $script:prefFile = Join-Path $script:prefRoot "ui-preferences.json"
        $script:prevUiPrefEnv = $env:KAANUTIL_UI_PREFS_PATH
        $env:KAANUTIL_UI_PREFS_PATH = $script:prefFile
        Set-Variable -Name 'winutildir' -Scope Global -Value ($script:prefRoot)
        $script:sync = [Hashtable]::Synchronized(@{ DryRun = $false })
        Set-Variable -Name 'sync' -Scope Global -Value ($script:sync)
    }

    AfterEach {
        if ($null -eq $script:prevUiPrefEnv) {
            Remove-Item Env:KAANUTIL_UI_PREFS_PATH -ErrorAction SilentlyContinue
        } else {
            $env:KAANUTIL_UI_PREFS_PATH = $script:prevUiPrefEnv
        }
        if ($script:prefRoot -and (Test-Path -LiteralPath $script:prefRoot)) {
            Remove-Item -LiteralPath $script:prefRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
        $script:sync = $null
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
        Remove-Variable -Name winutildir -Scope Global -ErrorAction SilentlyContinue
    }

    It "persists custom theme and font scale separately via merge without creating preferences.ini" {
        Save-KaanUiPreference -Theme "Catppuccin" | Should -BeTrue
        Save-KaanUiPreference -FontScale 1.25 | Should -BeTrue

        Test-Path -LiteralPath (Join-Path $script:prefRoot "preferences.ini") | Should -BeFalse
        Test-Path -LiteralPath $script:prefFile | Should -BeTrue

        $loaded = Get-KaanUiPreference -Path $script:prefFile
        $loaded.Theme | Should -BeExactly "Catppuccin"
        $loaded.FontScale | Should -Be 1.25
    }

    It "returns nulls gracefully for missing, corrupt, unknown theme, or out-of-range fontScale" {
        $missing = Get-KaanUiPreference -Path (Join-Path $script:prefRoot "does-not-exist.json")
        $missing.Theme | Should -BeNullOrEmpty
        $missing.FontScale | Should -BeNullOrEmpty

        [IO.File]::WriteAllText($script:prefFile, "{ not valid json", [Text.Encoding]::UTF8)
        $corrupt = Get-KaanUiPreference -Path $script:prefFile
        $corrupt.Theme | Should -BeNullOrEmpty
        $corrupt.FontScale | Should -BeNullOrEmpty

        [IO.File]::WriteAllText($script:prefFile, '{"theme":"NoSuchTheme","fontScale":9.99}', [Text.Encoding]::UTF8)
        $badVals = Get-KaanUiPreference -Path $script:prefFile
        $badVals.Theme | Should -BeNullOrEmpty
        $badVals.FontScale | Should -BeNullOrEmpty
    }

    It "skips persisting during DryRun when using default path" {
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun = $true
        Save-KaanUiPreference -Theme "Nord" | Should -BeFalse
        Test-Path -LiteralPath $script:prefFile | Should -BeFalse
    }

    It "works under Set-StrictMode -Version Latest without `$sync, rejects invalid themes/scales, preserves tr-TR InvariantCulture decimals, and skips during startup restore" {
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
        $script:sync = $null

        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            & {
                Set-StrictMode -Version Latest
                Save-KaanUiPreference -Theme "emerald" -FontScale 1.25 | Should -BeTrue
                $raw = [IO.File]::ReadAllText($script:prefFile, [Text.Encoding]::UTF8)
                $raw | Should -Match '"theme"\s*:\s*"Emerald"'
                $raw | Should -Match '"fontScale"\s*:\s*1\.25\b'
                $raw | Should -Not -Match '1,25'

                # Invalid theme, empty/whitespace theme, no-op save, or out-of-range fontScale must be rejected without clobbering existing file
                Save-KaanUiPreference -Theme "BogusTheme" | Should -BeFalse
                Save-KaanUiPreference -Theme "" | Should -BeFalse
                Save-KaanUiPreference -Theme "   " | Should -BeFalse
                Save-KaanUiPreference -Path $script:prefFile | Should -BeFalse
                Save-KaanUiPreference -FontScale 4.5 | Should -BeFalse
                Save-KaanUiPreference -FontScale ([double]::NaN) | Should -BeFalse

                $loaded = Get-KaanUiPreference -Path $script:prefFile
                $loaded.Theme | Should -BeExactly "Emerald"
                $loaded.FontScale | Should -Be 1.25

                # Rapid consecutive saves must succeed atomically and leave zero temp files
                foreach ($sc in @(1.0, 1.1, 1.15, 1.2, 1.3)) {
                    Save-KaanUiPreference -FontScale $sc | Should -BeTrue
                }
                @(Get-ChildItem -LiteralPath $script:prefRoot -Filter "*.tmp.*").Count | Should -Be 0
                (Get-KaanUiPreference -Path $script:prefFile).FontScale | Should -Be 1.3

                # Locale-comma fontScale string must be rejected
                [IO.File]::WriteAllText($script:prefFile, '{"theme":"Nord","fontScale":"1,25"}', [Text.Encoding]::UTF8)
                $commaRes = Get-KaanUiPreference -Path $script:prefFile
                $commaRes.Theme | Should -BeExactly "Nord"
                $commaRes.FontScale | Should -BeNullOrEmpty
            }
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }

        # Startup restore flag must suppress cascading writes on default path
        Set-Variable -Name 'sync' -Scope Global -Value ([Hashtable]::Synchronized(@{ DryRun = $false; preferences = @{ restoringUiPreferences = $true } }))
        $script:sync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Save-KaanUiPreference -Theme "Obsidian" | Should -BeFalse
    }

    It "recovers from a transient FileShare.None lock without clobbering saved theme, and aborts without clobbering on persistent lock" {
        Save-KaanUiPreference -Theme "Catppuccin" -FontScale 1.0 -Path $script:prefFile | Should -BeTrue

        # 1) Transient 90ms exclusive lock (e.g. AV scanner): must retry, succeed, and keep Theme="Catppuccin"
        $rs1 = [runspacefactory]::CreateRunspace()
        $rs1.Open()
        $ps1 = [powershell]::Create()
        $ps1.Runspace = $rs1
        $ready1 = [System.Threading.ManualResetEventSlim]::new($false)
        try {
            [void]$ps1.AddScript({
                param($FilePath, $Ready)
                $fs = [System.IO.File]::Open($FilePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
                $Ready.Set()
                try { Start-Sleep -Milliseconds 90 } finally { $fs.Dispose() }
            }).AddArgument($script:prefFile).AddArgument($ready1)
            $h1 = $ps1.BeginInvoke()
            $ready1.Wait(5000) | Should -BeTrue

            $saveTransient = Save-KaanUiPreference -FontScale 1.25 -Path $script:prefFile
            $null = $ps1.EndInvoke($h1)
        } finally {
            $ps1.Dispose(); $rs1.Close(); $rs1.Dispose(); $ready1.Dispose()
        }

        $saveTransient | Should -BeTrue
        $afterTransient = Get-KaanUiPreference -Path $script:prefFile
        $afterTransient.Theme | Should -BeExactly "Catppuccin"
        $afterTransient.FontScale | Should -Be 1.25
        @(Get-ChildItem -LiteralPath $script:prefRoot -Filter "*.tmp.*").Count | Should -Be 0

        # 2) Persistent lock held throughout the entire save call: must return $false and NEVER clobber Theme="Catppuccin" with "Dark"
        $holdLock = [System.IO.File]::Open($script:prefFile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
        try {
            $saveLocked = Save-KaanUiPreference -FontScale 1.5 -Path $script:prefFile
        } finally {
            $holdLock.Dispose()
        }

        $saveLocked | Should -BeFalse
        $afterLocked = Get-KaanUiPreference -Path $script:prefFile
        $afterLocked.Theme | Should -BeExactly "Catppuccin"
        $afterLocked.FontScale | Should -Be 1.25
        @(Get-ChildItem -LiteralPath $script:prefRoot -Filter "*.tmp.*").Count | Should -Be 0
    }
}
