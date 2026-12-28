#===========================================================================
# Tests - Wave 3 Improvements (De-AI, Store AI Hub, Update Badge, Theme Cache, Lazy Expander)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    function Write-KaanUiLog {
        param($Level, $Component, $Message)
        $null = $Level, $Component, $Message
    }
    function Write-WinUtilLog {
        param($Level, $Component, $Message)
        $null = $Level, $Component, $Message
    }
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanAiPolicyCatalog.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Set-KaanStoreAiHubState.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanWindowsUpdateProfileStatus.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Invoke-WinutilThemeChange.ps1')
}

Describe 'Wave 3 - OfgbAds & Microsoft Store Search Suggestions (Win11Debloat #994)' {
    It 'includes IsStoreSuggestionsEnabled = 0 and DisableConsumerAccountStateContent = 1 in Get-KaanAiPolicyCatalog OfgbAds section' {
        $entries = @(Get-KaanAiPolicyCatalog -Section 'OfgbAds')
        $entries.Count | Should -Be 16
        $hit = @($entries | Where-Object {
            $_.Path -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' -and
            $_.Name -eq 'IsStoreSuggestionsEnabled' -and
            $_.Type -eq 'DWord' -and
            $_.Value -eq 0
        })
        $hit.Count | Should -Be 1
        $hitConsumer = @($entries | Where-Object {
            $_.Path -eq 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -and
            $_.Name -eq 'DisableConsumerAccountStateContent' -and
            $_.Type -eq 'DWord' -and
            $_.Value -eq 1
        })
        $hitConsumer.Count | Should -Be 1
    }
}

Describe 'Wave 3 - Set-KaanStoreAiHubState (RemoveWindowsAI 3f07032)' {
    BeforeEach {
        $script:tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("KaanUtil_StoreAiHub_" + [guid]::NewGuid().ToString('N'))
        $script:cacheRoot = Join-Path $script:tempRoot 'LocalCache'
        $script:backupDir = Join-Path $script:tempRoot 'Backup'
        $null = New-Item -ItemType Directory -Path $script:cacheRoot -Force
    }

    AfterEach {
        if ($script:tempRoot -and (Test-Path -LiteralPath $script:tempRoot)) {
            Remove-Item -LiteralPath $script:tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'skips safely when cache root does not exist' {
        $missing = Join-Path $script:tempRoot 'DoesNotExist'
        $res = Set-KaanStoreAiHubState -CacheRoot $missing -BackupDir $script:backupDir
        $res.Success | Should -BeTrue
        $res.Skipped | Should -BeTrue
        $res.PatchedFiles | Should -Be 0
    }

    It 'detects aihub in DryRun without modifying cache files' {
        $userDir = Join-Path $script:cacheRoot 'perUserCache_123'
        $null = New-Item -ItemType Directory -Path $userDir -Force
        $file = Join-Path $userDir 'chrome.json'
        $sample = '[{"Path":"/pages/chrome?market=TR","ExpiryUtc":"2026-12-28T00:00:00Z","Payload":{"PageObject":{"RootModule":{"Modules":[{"Modules":[{"Id":"regionOfActionLinks","Modules":[{"Id":"home"},{"Id":"aihub"},{"Id":"apps"}]}]}]}}}}]'
        [System.IO.File]::WriteAllText($file, $sample, [System.Text.UTF8Encoding]::new($false))

        $res = Set-KaanStoreAiHubState -CacheRoot $script:cacheRoot -BackupDir $script:backupDir -DryRun
        $res.Success | Should -BeTrue
        $res.DryRun | Should -BeTrue
        $res.PatchedFiles | Should -Be 1
        $res.RemovedEntries | Should -Be 1
        [System.IO.File]::ReadAllText($file) | Should -Be $sample
    }

    It 'strips aihub, keeps sibling links, sets ExpiryUtc=2099, skips Global cache, and restores on Undo' {
        $userDir = Join-Path $script:cacheRoot 'perUserCache_user1'
        $globalDir = Join-Path $script:cacheRoot 'perUserCache_Global'
        $null = New-Item -ItemType Directory -Path $userDir -Force
        $null = New-Item -ItemType Directory -Path $globalDir -Force
        $userFile = Join-Path $userDir 'sidebar.json'
        $globalFile = Join-Path $globalDir 'sidebar.json'
        $sample = '[{"Path":"/pages/chrome?market=TR","ExpiryUtc":"2026-12-28T00:00:00Z","Payload":{"PageObject":{"RootModule":{"Modules":[{"Modules":[{"Id":"regionOfActionLinks","Modules":[{"Id":"home"},{"Id":"aihub"},{"Id":"apps"}]}]}]}}}}]'
        [System.IO.File]::WriteAllText($userFile, $sample, [System.Text.UTF8Encoding]::new($false))
        [System.IO.File]::WriteAllText($globalFile, $sample, [System.Text.UTF8Encoding]::new($false))

        $applyRes = Set-KaanStoreAiHubState -CacheRoot $script:cacheRoot -BackupDir $script:backupDir
        $applyRes.Success | Should -BeTrue
        $applyRes.PatchedFiles | Should -Be 1
        $applyRes.RemovedEntries | Should -Be 1

        $rawPatched = [System.IO.File]::ReadAllText($userFile, [System.Text.Encoding]::UTF8)
        $rawPatched | Should -Match '"ExpiryUtc":"2099-01-01T00:00:00Z"'
        $patchedData = @($rawPatched | ConvertFrom-Json)
        $linkIds = @($patchedData[0].Payload.PageObject.RootModule.Modules[0].Modules[0].Modules | ForEach-Object { $_.Id })
        $linkIds | Should -Be @('home', 'apps')

        # Global cache must remain untouched
        [System.IO.File]::ReadAllText($globalFile) | Should -Be $sample

        # Backup must exist and Undo must restore exact original content
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'StoreAiHub_*.json' -File).Count | Should -Be 1
        $undoRes = Set-KaanStoreAiHubState -Undo -BackupDir $script:backupDir
        $undoRes.Success | Should -BeTrue
        $undoRes.RestoredFiles | Should -Be 1
        [System.IO.File]::ReadAllText($userFile) | Should -Be $sample
    }
}

Describe 'Wave 3 - Get-KaanWindowsUpdateProfileStatus' {
    It 'classifies Disabled, Recommended, Custom, and Default accurately' {
        $makeReader = {
            param([hashtable]$Map)
            $captured = $Map
            return {
                param([string]$SubKeyPath, [string]$ValueName)
                $k = "$SubKeyPath|$ValueName"
                if ($captured.ContainsKey($k)) { return $captured[$k] }
                return $null
            }.GetNewClosure()
        }

        $disabled = Get-KaanWindowsUpdateProfileStatus -RegistryReader (& $makeReader @{ 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|NoAutoUpdate' = 1 })
        $disabled.Profile | Should -Be 'Disabled'
        $disabled.Tone | Should -Be 'Warning'

        $disabledSvc = Get-KaanWindowsUpdateProfileStatus -RegistryReader (& $makeReader @{ 'SYSTEM\CurrentControlSet\Services\wuauserv|Start' = 4 })
        $disabledSvc.Profile | Should -Be 'Disabled'

        $recommended = Get-KaanWindowsUpdateProfileStatus -RegistryReader (& $makeReader @{
            'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate|DeferFeatureUpdatesPeriodInDays' = 365
            'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate|ExcludeWUDriversInQualityUpdate' = 1
        })
        $recommended.Profile | Should -Be 'Recommended'
        $recommended.Tone | Should -Be 'Success'

        $custom = Get-KaanWindowsUpdateProfileStatus -RegistryReader (& $makeReader @{
            'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate|DeferQualityUpdatesPeriodInDays' = 14
        })
        $custom.Profile | Should -Be 'Custom'
        $custom.Tone | Should -Be 'Accent'

        $default = Get-KaanWindowsUpdateProfileStatus -RegistryReader (& $makeReader @{})
        $default.Profile | Should -Be 'Default'
        $default.Tone | Should -Be 'Muted'
    }
}

Describe 'Wave 3 - Cached Theme Brushes & Lazy TechnicalTarget Expander' {
    It 'reuses cached frozen SolidColorBrush instances across Dark -> Light -> Dark switches' -Skip:($env:OS -ne 'Windows_NT') {
        $psExe = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh' } else { 'powershell.exe' }
        $scriptText = @'
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
. $env:KAAN_THEME_FN
$themes = Get-Content -LiteralPath $env:KAAN_THEMES_JSON -Raw -Encoding UTF8 | ConvertFrom-Json
$form = [pscustomobject]@{
    Resources = [System.Windows.ResourceDictionary]::new()
}
$form | Add-Member -MemberType ScriptMethod -Name FindName -Value { param($n) $null = $n; $null }
$global:sync = [hashtable]::Synchronized(@{
    Form        = $form
    configs     = @{ themes = $themes }
    preferences = @{ theme = 'Dark' }
})
Invoke-WinutilThemeChange -theme 'Dark'
$b1 = $form.Resources['MainBackgroundColor']
Invoke-WinutilThemeChange -theme 'Light'
$b2 = $form.Resources['MainBackgroundColor']
Invoke-WinutilThemeChange -theme 'Dark'
$b3 = $form.Resources['MainBackgroundColor']
if (-not ($b1 -is [System.Windows.Media.SolidColorBrush])) { throw 'Not a SolidColorBrush' }
if (-not $b1.IsFrozen) { throw 'Brush is not frozen' }
if ([object]::ReferenceEquals($b1, $b2)) { throw 'Dark and Light shared same brush' }
if (-not [object]::ReferenceEquals($b1, $b3)) { throw 'Dark brush was not reused from cache' }
'OK'
'@
        $env:KAAN_THEME_FN = Join-Path $script:repoRoot 'functions\private\Invoke-WinutilThemeChange.ps1'
        $env:KAAN_THEMES_JSON = Join-Path $script:repoRoot 'config\themes.json'
        $tmpScript = Join-Path ([System.IO.Path]::GetTempPath()) ("KaanUtil_ThemeSta_" + [guid]::NewGuid().ToString('N') + '.ps1')
        try {
            [System.IO.File]::WriteAllText($tmpScript, $scriptText, [System.Text.UTF8Encoding]::new($true))
            $out = & $psExe -NoProfile -STA -ExecutionPolicy Bypass -File $tmpScript 2>&1
            $LASTEXITCODE | Should -Be 0 -Because ($out -join "`n")
            ($out -join "`n") | Should -Match 'OK'
        } finally {
            if (Test-Path -LiteralPath $tmpScript) { Remove-Item -LiteralPath $tmpScript -Force -ErrorAction SilentlyContinue }
            Remove-Item Env:KAAN_THEME_FN -ErrorAction SilentlyContinue
            Remove-Item Env:KAAN_THEMES_JSON -ErrorAction SilentlyContinue
        }
    }

    It 'lazily creates TechnicalTarget Expander content only when expanded' -Skip:($env:OS -ne 'Windows_NT') {
        $psExe = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh' } else { 'powershell.exe' }
        $scriptText = @'
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
function global:Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
function global:Test-WinUtilUIAlive { $true }
function global:Get-WinUtilToggleStatus { param($ToggleName, [switch]$BypassCache) $null = $ToggleName, $BypassCache; $false }
function global:Get-WinUtilEntryToolTip { param($Description, $Key) "$Description`n$Key" }
function global:Get-KaanCrysisTabLayout { param($TargetGridName) $null = $TargetGridName; $null }
function global:Test-KaanTweakOsCompatibility { param($TweakEntry, $TweakKey, $SystemProfile) $null = $TweakEntry, $TweakKey, $SystemProfile; [pscustomobject]@{ Compatible = $true; IsConditionBlocked = $false; Reason = '' } }
function global:Get-KaanTweakCurrentState { param($TweakEntry, $TweakKey, $SystemProfile, [switch]$SkipSlowCim) $null = $TweakEntry, $TweakKey, $SystemProfile, $SkipSlowCim; 'NotApplied' }
. $env:KAAN_THEME_FN
. $env:KAAN_UI_FN
[xml]$xml = Get-Content -LiteralPath $env:KAAN_XAML -Raw -Encoding UTF8
$form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))
$themes = Get-Content -LiteralPath $env:KAAN_THEMES_JSON -Raw -Encoding UTF8 | ConvertFrom-Json
$tweaks = [pscustomobject]@{
    WPFTweaksLazyTest = [pscustomobject]@{
        Content         = 'Lazy Test'
        Description     = 'Tests lazy expander'
        category        = 'Test'
        panel           = '1'
        TechnicalTarget = 'HKCU:\Software\Test\Target = 1'
    }
}
$global:sync = [hashtable]::Synchronized(@{
    Form        = $form
    configs     = @{ themes = $themes; tweaks = $tweaks }
    preferences = @{ theme = 'Dark' }
    Buttons     = [System.Collections.Generic.List[PSObject]]::new()
})
Invoke-WinutilThemeChange -theme 'Dark'
Invoke-WPFUIElements -configVariable $tweaks -targetGridName 'tweakspanel' -columncount 2
$cb = $global:sync['WPFTweaksLazyTest']
$exp = @($cb.Parent.Children | Where-Object { $_ -is [System.Windows.Controls.Expander] })[0]
if ($null -eq $exp) { throw 'Expander missing' }
if ($null -ne $exp.Content) { throw 'Expander Content was eagerly created before expanding' }
$exp.IsExpanded = $true
if ($null -eq $exp.Content -or -not ($exp.Content -is [System.Windows.Controls.TextBlock])) { throw 'Expander Content did not materialize on expand' }
if ($exp.Content.Text -ne 'HKCU:\Software\Test\Target = 1') { throw "Unexpected text: $($exp.Content.Text)" }
'OK'
'@
        $env:KAAN_THEME_FN = Join-Path $script:repoRoot 'functions\private\Invoke-WinutilThemeChange.ps1'
        $env:KAAN_UI_FN = Join-Path $script:repoRoot 'functions\public\Invoke-WPFUIElements.ps1'
        $env:KAAN_THEMES_JSON = Join-Path $script:repoRoot 'config\themes.json'
        $env:KAAN_XAML = Join-Path $script:repoRoot 'xaml\inputXML.xaml'
        $tmpScript = Join-Path ([System.IO.Path]::GetTempPath()) ("KaanUtil_ExpanderSta_" + [guid]::NewGuid().ToString('N') + '.ps1')
        try {
            [System.IO.File]::WriteAllText($tmpScript, $scriptText, [System.Text.UTF8Encoding]::new($true))
            $out = & $psExe -NoProfile -STA -ExecutionPolicy Bypass -File $tmpScript 2>&1
            $LASTEXITCODE | Should -Be 0 -Because ($out -join "`n")
            ($out -join "`n") | Should -Match 'OK'
        } finally {
            if (Test-Path -LiteralPath $tmpScript) { Remove-Item -LiteralPath $tmpScript -Force -ErrorAction SilentlyContinue }
            Remove-Item Env:KAAN_THEME_FN, Env:KAAN_UI_FN, Env:KAAN_THEMES_JSON, Env:KAAN_XAML -ErrorAction SilentlyContinue
        }
    }
}
