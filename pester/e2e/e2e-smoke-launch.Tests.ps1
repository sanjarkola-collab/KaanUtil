#===========================================================================
# Tests - E2E F3 Dual-Shell WPF/XAML Parse & Live STA Smoke Launch
# Tiers: Tier 1 (5 tests) & Tier 2 (6 tests)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:xamlPath = Join-Path $script:repoRoot 'xaml\inputXML.xaml'
    $script:windowsPowerShell = (Get-Command powershell.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $script:powerShellCore = (Get-Command pwsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $script:primaryEngine = if ($script:powerShellCore) { $script:powerShellCore } else { $script:windowsPowerShell }

    function script:Get-E2EHostFilesystemSnapshot {
        param(
            [Parameter(Mandatory)]
            [string]$RepoRoot,
            [Parameter(Mandatory)]
            [string]$HostLocalAppData
        )

        $hostLogsDir = Join-Path $HostLocalAppData 'winutil\logs'
        $hostLogs = @()
        if (Test-Path -LiteralPath $hostLogsDir -PathType Container) {
            $hostLogs = @(Get-ChildItem -LiteralPath $hostLogsDir -File -ErrorAction SilentlyContinue |
                Sort-Object FullName |
                ForEach-Object { '{0}|{1}|{2}' -f $_.FullName, $_.Length, $_.LastWriteTimeUtc.Ticks })
        }

        $repoLogs = @(Get-ChildItem -LiteralPath $RepoRoot -Recurse -File -Filter '*.log' -ErrorAction SilentlyContinue |
            Sort-Object FullName |
            ForEach-Object { '{0}|{1}|{2}' -f $_.FullName, $_.Length, $_.LastWriteTimeUtc.Ticks })

        $repoRuntimeDirs = @()
        foreach ($rel in @('winutil', 'tools\Logs', 'tools\Reports', 'tools\State')) {
            $candidate = Join-Path $RepoRoot $rel
            if (Test-Path -LiteralPath $candidate) {
                $repoRuntimeDirs += $candidate
            }
        }

        return [pscustomobject]@{
            HostLogs        = $hostLogs
            RepoLogs        = $repoLogs
            RepoRuntimeDirs = $repoRuntimeDirs
        }
    }

    function script:New-E2ESmokeBuildCopy {
        param(
            [Parameter(Mandatory)]
            [string]$Name
        )

        $copyRoot = Join-Path $TestDrive $Name
        if (Test-Path -LiteralPath $copyRoot) {
            Remove-Item -LiteralPath $copyRoot -Recurse -Force
        }
        New-Item -ItemType Directory -Path $copyRoot -Force | Out-Null

        foreach ($folder in @('scripts', 'functions', 'config', 'xaml')) {
            Copy-Item -LiteralPath (Join-Path $script:repoRoot $folder) -Destination $copyRoot -Recurse -Force
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot 'Compile.ps1') -Destination $copyRoot -Force

        foreach ($optionalInput in @('tools\autounattend.xml', 'tools\DriverManager.ps1', 'assets\KaanProfile.ps1', 'assets\offline\manifest.json')) {
            $optionalSource = Join-Path $script:repoRoot $optionalInput
            if (Test-Path -LiteralPath $optionalSource -PathType Leaf) {
                $optionalTarget = Join-Path $copyRoot $optionalInput
                New-Item -ItemType Directory -Path (Split-Path -Parent $optionalTarget) -Force | Out-Null
                Copy-Item -LiteralPath $optionalSource -Destination $optionalTarget -Force
            }
        }

        $utf8Bom = New-Object System.Text.UTF8Encoding($true)

        # 1. Bypass UAC elevation gate in the $TestDrive copy of scripts\start.ps1
        $startPath = Join-Path $copyRoot 'scripts\start.ps1'
        $startText = [System.IO.File]::ReadAllText($startPath, [System.Text.Encoding]::UTF8)
        $elevationPattern = '(?m)^([ \t]*)if\s*\(\s*!\(\[Security\.Principal\.WindowsPrincipal\]\[Security\.Principal\.WindowsIdentity\]::GetCurrent\(\)\)\.IsInRole\(\[Security\.Principal\.WindowsBuiltInRole\]::Administrator\)\s*\)\s*\{'
        $elevationMatches = [regex]::Matches($startText, $elevationPattern)
        if ($elevationMatches.Count -ne 1) {
            throw "Expected 1 elevation gate in '$startPath', found $($elevationMatches.Count)."
        }
        $patchedStartText = [regex]::Replace($startText, $elevationPattern, '$1if ($false) { # E2E smoke elevation bypass')
        $patchedStartText = ($patchedStartText -replace "`r`n|`r|`n", "`r`n")
        [System.IO.File]::WriteAllText($startPath, $patchedStartText, $utf8Bom)

        # 2. Inject AST-located smoke telemetry probe in the $TestDrive copy of Start-WinUtilUserInterface.ps1
        $uiPath = Join-Path $copyRoot 'functions\private\Start-WinUtilUserInterface.ps1'
        $uiText = [System.IO.File]::ReadAllText($uiPath, [System.Text.Encoding]::UTF8)
        $tokens = $null
        $parseErrors = $null
        $uiAst = [System.Management.Automation.Language.Parser]::ParseInput($uiText, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors.Count -gt 0) {
            throw "Failed to parse '$uiPath': $($parseErrors[0].Message)"
        }

        $contentRenderedCalls = @($uiAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $node.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
            $node.Member.Value -eq 'Add_ContentRendered'
        }, $true))
        if ($contentRenderedCalls.Count -ne 1) {
            throw "Expected 1 Add_ContentRendered call in '$uiPath', found $($contentRenderedCalls.Count)."
        }
        $renderedScriptBlock = $contentRenderedCalls[0].Arguments |
            Where-Object { $_ -is [System.Management.Automation.Language.ScriptBlockExpressionAst] } |
            Select-Object -First 1
        if ($null -eq $renderedScriptBlock) {
            throw "Could not locate ScriptBlockExpressionAst for Add_ContentRendered in '$uiPath'."
        }
        $renderedInsertOffset = $renderedScriptBlock.Extent.EndOffset - 1

        $showDialogCalls = @($uiAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
            $node.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
            $node.Member.Value -eq 'ShowDialog'
        }, $true))
        if ($showDialogCalls.Count -ne 1) {
            throw "Expected 1 ShowDialog call in '$uiPath', found $($showDialogCalls.Count)."
        }
        $showDialogNode = $showDialogCalls[0]
        while ($null -ne $showDialogNode.Parent -and
            -not ($showDialogNode.Parent -is [System.Management.Automation.Language.StatementBlockAst]) -and
            -not ($showDialogNode.Parent -is [System.Management.Automation.Language.NamedBlockAst])) {
            $showDialogNode = $showDialogNode.Parent
        }
        $showDialogInsertOffset = $showDialogNode.Extent.StartOffset

        if ($showDialogInsertOffset -le $renderedInsertOffset) {
            throw "Unexpected AST offset order: ShowDialog ($showDialogInsertOffset) <= Add_ContentRendered ($renderedInsertOffset)."
        }

        $smokeTimerSnippet = @'
    if (-not [string]::IsNullOrWhiteSpace($env:KAAN_E2E_SMOKE_OUT)) {
        $e2eSmokeStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        $e2eSmokeTimer = New-Object System.Windows.Threading.DispatcherTimer
        $e2eSmokeTimer.Interval = [TimeSpan]::FromMilliseconds(100)
        $e2eSmokeTimer.Add_Tick({
            param($timerSender, $timerArgs)
            $null = $timerArgs
            $tabStateReady = $false
            if ($null -ne $sync.TabBuildState -and -not [string]::IsNullOrWhiteSpace([string]$sync.currentTab)) {
                if ($sync.TabBuildState[[string]$sync.currentTab] -eq 'Ready') {
                    $tabStateReady = $true
                }
            }
            $renderedDone = ($sync['E2EContentRenderedDone'] -eq $true)
            $timedOut = ($e2eSmokeStopwatch.Elapsed.TotalSeconds -ge 20)
            if (($renderedDone -and $tabStateReady) -or $timedOut) {
                $timerSender.Stop()
                if ($env:KAAN_E2E_SIMULATE_ACTIVE_JOB -eq '1') {
                    $sync.ActiveJob = 'E2E-SimulatedActiveJob'
                }
                $themeText = if ($null -ne $sync.ThemeButton) { [string]$sync.ThemeButton.Content } else { '' }
                $themeCode = if (-not [string]::IsNullOrEmpty($themeText)) { [int][char]$themeText[0] } else { -1 }
                $offlineVis = if ($null -ne $sync.WPFOfflineBanner) { [string]$sync.WPFOfflineBanner.Visibility } else { 'Missing' }
                $dryRunVis = if ($null -ne $sync.WPFDryRunBanner) { [string]$sync.WPFDryRunBanner.Visibility } else { 'Missing' }
                $dryRunChecked = if ($null -ne $sync.WPFToggleDryRun) { [bool]$sync.WPFToggleDryRun.IsChecked } else { $false }
                $tab1Enabled = if ($null -ne $sync.WPFTab1BT) { [bool]$sync.WPFTab1BT.IsEnabled } else { $false }
                $sync.ForceClose = $true
                $payload = [ordered]@{
                    TimedOut                = $timedOut
                    ElapsedMs               = [int]$e2eSmokeStopwatch.ElapsedMilliseconds
                    FormTitle               = [string]$sync.Form.Title
                    MinWidth                = [double]$sync.Form.MinWidth
                    MinHeight               = [double]$sync.Form.MinHeight
                    CurrentTab              = [string]$sync.currentTab
                    StartTab                = [string]$sync.StartTab
                    TabReady                = $tabStateReady
                    ContentRenderedDone     = $renderedDone
                    UIUnhandledErrors       = [int]$sync.UIUnhandledErrors
                    DryRun                  = [bool]$sync.DryRun
                    Offline                 = [bool]$sync.Offline
                    OfflineBannerVisibility = $offlineVis
                    DryRunBannerVisibility  = $dryRunVis
                    DryRunToggleChecked     = $dryRunChecked
                    Tab1Enabled             = $tab1Enabled
                    ThemeButtonContent      = $themeText
                    ThemeButtonCodePoint    = $themeCode
                    ActiveJobAtClose        = [string]$sync.ActiveJob
                    ForceCloseAtClose       = [bool]$sync.ForceClose
                    TranscriptPath          = [string]$sync.transcriptPath
                }
                $jsonOut = $payload | ConvertTo-Json -Depth 4
                [System.IO.File]::WriteAllText($env:KAAN_E2E_SMOKE_OUT, $jsonOut, (New-Object System.Text.UTF8Encoding($false)))
                $sync.Form.Close()
            }
        })
        $e2eSmokeTimer.Start()
    }

'@

        $renderedFlagSnippet = "`r`n        `$sync['E2EContentRenderedDone'] = `$true`r`n    "
        $patchedUiText = $uiText.Insert($showDialogInsertOffset, $smokeTimerSnippet).Insert($renderedInsertOffset, $renderedFlagSnippet)
        $patchedUiText = ($patchedUiText -replace "`r`n|`r|`n", "`r`n")

        $patchedTokens = $null
        $patchedErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($patchedUiText, [ref]$patchedTokens, [ref]$patchedErrors)
        if ($patchedErrors.Count -gt 0) {
            throw "Patched Start-WinUtilUserInterface.ps1 has AST errors: $($patchedErrors[0].Message)"
        }
        [System.IO.File]::WriteAllText($uiPath, $patchedUiText, $utf8Bom)

        $compileOutput = & $script:primaryEngine -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $copyRoot 'Compile.ps1') 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Smoke Compile.ps1 failed with exit code $($LASTEXITCODE):`n$($compileOutput | Out-String)"
        }
        $compiledFile = Join-Path $copyRoot 'output\KaanUtil.ps1'
        if (-not (Test-Path -LiteralPath $compiledFile -PathType Leaf)) {
            throw "Expected compiled smoke script missing at '$compiledFile'."
        }

        return [pscustomobject]@{
            BuildRoot    = $copyRoot
            CompiledPath = $compiledFile
        }
    }

    function script:Get-E2EXamlNameAudit {
        param(
            [Parameter(Mandatory)]
            [System.Xml.XmlDocument]$XmlDocument
        )

        $xamlNs = 'http://schemas.microsoft.com/winfx/2006/xaml'
        $scopeMaps = @{}
        $emptyNames = @()
        $duplicates = @()
        $totalNames = 0

        foreach ($node in $XmlDocument.SelectNodes('//*')) {
            foreach ($attr in $node.Attributes) {
                if ($attr.LocalName -ne 'Name') {
                    continue
                }
                if ($attr.NamespaceURI -ne '' -and $attr.NamespaceURI -ne $xamlNs) {
                    continue
                }

                $totalNames++
                $controlName = [string]$attr.Value
                if ([string]::IsNullOrWhiteSpace($controlName)) {
                    $emptyNames += $node.LocalName
                    continue
                }

                $scopeId = 'Root'
                $parent = $node.ParentNode
                while ($null -ne $parent -and $parent.NodeType -ne [System.Xml.XmlNodeType]::Document) {
                    if ($parent.LocalName -match '(?i)(?:Template|Style)$' -or
                        $parent.LocalName -in @('Window', 'Page', 'UserControl')) {
                        $depthParts = New-Object System.Collections.Generic.List[string]
                        $cursor = $parent
                        while ($null -ne $cursor -and $cursor.NodeType -eq [System.Xml.XmlNodeType]::Element) {
                            $ordinal = 1
                            $prev = $cursor.PreviousSibling
                            while ($null -ne $prev) {
                                if ($prev.NodeType -eq [System.Xml.XmlNodeType]::Element -and $prev.LocalName -eq $cursor.LocalName) {
                                    $ordinal++
                                }
                                $prev = $prev.PreviousSibling
                            }
                            $depthParts.Insert(0, "$($cursor.LocalName)[$ordinal]")
                            $cursor = $cursor.ParentNode
                        }
                        $scopeId = '/' + ($depthParts -join '/')
                        break
                    }
                    $parent = $parent.ParentNode
                }

                if (-not $scopeMaps.ContainsKey($scopeId)) {
                    $scopeMaps[$scopeId] = @{}
                }
                if ($scopeMaps[$scopeId].ContainsKey($controlName)) {
                    $duplicates += "$scopeId::$controlName"
                } else {
                    $scopeMaps[$scopeId][$controlName] = $true
                }
            }
        }

        return [pscustomobject]@{
            TotalNames = $totalNames
            EmptyNames = $emptyNames
            Duplicates = $duplicates
        }
    }

    function script:Read-E2ESharedTextFile {
        param(
            [Parameter(Mandatory)]
            [string]$Path
        )

        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            return ''
        }

        $fs = New-Object System.IO.FileStream(
            $Path,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            ([System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete)
        )
        try {
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8, $true)
            try {
                return $sr.ReadToEnd()
            } finally {
                $sr.Dispose()
            }
        } finally {
            $fs.Dispose()
        }
    }

    function script:Invoke-E2ESmokeLaunch {
        param(
            [Parameter(Mandatory)]
            [string]$EnginePath,
            [string[]]$ScriptArguments = @(),
            [int]$TimeoutSeconds = 30,
            [switch]$SimulateActiveJob,
            [string]$LocalAppDataOverride = '',
            [string]$ForceCulture = ''
        )

        $runDir = Join-Path $TestDrive ('smoke_run_' + [guid]::NewGuid().ToString('N'))
        $localAppDataDir = if (-not [string]::IsNullOrWhiteSpace($LocalAppDataOverride)) {
            $LocalAppDataOverride
        } else {
            Join-Path $runDir 'LocalAppData'
        }
        $tempDir = Join-Path $runDir 'Temp'
        $smokeOutPath = Join-Path $runDir 'smoke-telemetry.json'

        if ([string]::IsNullOrWhiteSpace($script:smokeIoRoot)) {
            $script:smokeIoRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('kaan_e2e_smoke_io_' + [guid]::NewGuid().ToString('N'))
        }
        $ioRunDir = Join-Path $script:smokeIoRoot ('run_' + [guid]::NewGuid().ToString('N'))
        $stdoutPath = Join-Path $ioRunDir 'stdout.log'
        $stderrPath = Join-Path $ioRunDir 'stderr.log'

        New-Item -ItemType Directory -Path $runDir, $localAppDataDir, $tempDir, $ioRunDir -Force | Out-Null

        if (-not [string]::IsNullOrWhiteSpace($ForceCulture)) {
            $escapedCompiledPath = $script:smokeCompiledPath.Replace("'", "''")
            $escapedCulture = $ForceCulture.Replace("'", "''")
            $escapedArgs = ($ScriptArguments | ForEach-Object {
                if ($_ -match '^-[A-Za-z][A-Za-z0-9_]*$') {
                    $_
                } else {
                    "'" + $_.Replace("'", "''") + "'"
                }
            }) -join ' '
            $invokeArgsExpr = if ([string]::IsNullOrWhiteSpace($escapedArgs)) { '' } else { " $escapedArgs" }
            $commandBody = @(
                "`$c = [System.Globalization.CultureInfo]::GetCultureInfo('$escapedCulture')",
                '[System.Threading.Thread]::CurrentThread.CurrentCulture = $c',
                '[System.Threading.Thread]::CurrentThread.CurrentUICulture = $c',
                '[System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = $c',
                '[System.Globalization.CultureInfo]::DefaultThreadCurrentUICulture = $c',
                "`$global:LASTEXITCODE = 0",
                "& '$escapedCompiledPath'$invokeArgsExpr",
                'exit $(if ($null -ne $LASTEXITCODE) { [int]$LASTEXITCODE } else { 0 })'
            ) -join '; '
            $encodedCommand = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($commandBody))
            $argTokens = @(
                '-NoLogo',
                '-NoProfile',
                '-NonInteractive',
                '-STA',
                '-ExecutionPolicy', 'Bypass',
                '-EncodedCommand', $encodedCommand
            )
        } else {
            $argTokens = @(
                '-NoLogo',
                '-NoProfile',
                '-NonInteractive',
                '-STA',
                '-ExecutionPolicy', 'Bypass',
                '-File', ('"' + $script:smokeCompiledPath + '"')
            ) + $ScriptArguments
        }

        $envKeys = @('LOCALAPPDATA', 'TEMP', 'TMP', 'KAAN_E2E_SMOKE_OUT', 'KAAN_E2E_SIMULATE_ACTIVE_JOB')
        $savedEnv = @{}
        foreach ($envKey in $envKeys) {
            $savedEnv[$envKey] = [System.Environment]::GetEnvironmentVariable($envKey, 'Process')
        }

        $proc = $null
        try {
            [System.Environment]::SetEnvironmentVariable('LOCALAPPDATA', $localAppDataDir, 'Process')
            [System.Environment]::SetEnvironmentVariable('TEMP', $tempDir, 'Process')
            [System.Environment]::SetEnvironmentVariable('TMP', $tempDir, 'Process')
            [System.Environment]::SetEnvironmentVariable('KAAN_E2E_SMOKE_OUT', $smokeOutPath, 'Process')
            [System.Environment]::SetEnvironmentVariable('KAAN_E2E_SIMULATE_ACTIVE_JOB', $(if ($SimulateActiveJob) { '1' } else { '0' }), 'Process')

            $proc = Start-Process -FilePath $EnginePath `
                -ArgumentList ($argTokens -join ' ') `
                -WorkingDirectory $ioRunDir `
                -RedirectStandardOutput $stdoutPath `
                -RedirectStandardError $stderrPath `
                -WindowStyle Hidden `
                -PassThru
        } finally {
            foreach ($envKey in $envKeys) {
                [System.Environment]::SetEnvironmentVariable($envKey, $savedEnv[$envKey], 'Process')
            }
        }

        try {
            $null = $proc.Handle
            $exitedInTime = $proc.WaitForExit($TimeoutSeconds * 1000)
            $timedOut = -not $exitedInTime
            if ($timedOut) {
                try {
                    $proc.Kill()
                } catch {
                    Write-Verbose ("Smoke process kill skipped: " + $_.Exception.Message)
                }
                $proc.WaitForExit(5000) | Out-Null
                $exitCode = -1
            } else {
                $proc.WaitForExit()
                $exitCode = [int]$proc.ExitCode
            }
        } finally {
            $proc.Dispose()
        }

        $stdout = Read-E2ESharedTextFile -Path $stdoutPath
        $stderr = Read-E2ESharedTextFile -Path $stderrPath
        Remove-Item -LiteralPath $ioRunDir -Recurse -Force -ErrorAction SilentlyContinue

        $telemetry = $null
        if (Test-Path -LiteralPath $smokeOutPath -PathType Leaf) {
            $rawJson = [System.IO.File]::ReadAllText($smokeOutPath, [System.Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($rawJson)) {
                $telemetry = $rawJson | ConvertFrom-Json
            }
        }

        return [pscustomobject]@{
            ExitCode        = $exitCode
            TimedOut        = $timedOut
            Stdout          = $stdout
            Stderr          = $stderr
            Telemetry       = $telemetry
            TelemetryPath   = $smokeOutPath
            LocalAppDataDir = $localAppDataDir
            TempDir         = $tempDir
            RunDir          = $runDir
        }
    }

    $script:smokeIoRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('kaan_e2e_smoke_io_' + [guid]::NewGuid().ToString('N'))
    $script:smokeBuild = New-E2ESmokeBuildCopy -Name 'smoke-build'
    $script:smokeBuildRoot = $script:smokeBuild.BuildRoot
    $script:smokeCompiledPath = $script:smokeBuild.CompiledPath
}

Describe 'F3: Dual-Shell WPF/XAML Parse & Live STA Smoke Launch' -Tag 'E2E', 'F3' {

    Context 'Tier 1: Feature Coverage' -Tag 'Tier1' {

        It 'parses xaml/inputXML.xaml as strict XML and loads via XamlReader on an STA thread with 0 errors' -Tag 'E2E', 'Tier1', 'F3' {
            $xamlText = [System.IO.File]::ReadAllText($script:xamlPath, [System.Text.Encoding]::UTF8)
            $xmlSettings = New-Object System.Xml.XmlReaderSettings
            $xmlSettings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
            $xmlSettings.XmlResolver = $null

            $stringReader = New-Object System.IO.StringReader($xamlText)
            $xmlReader = [System.Xml.XmlReader]::Create($stringReader, $xmlSettings)
            $xmlDoc = New-Object System.Xml.XmlDocument
            $xmlDoc.XmlResolver = $null
            try {
                $xmlDoc.Load($xmlReader)
            } finally {
                $xmlReader.Dispose()
                $stringReader.Dispose()
            }

            $nameAudit = Get-E2EXamlNameAudit -XmlDocument $xmlDoc
            $nameAudit.TotalNames | Should -BeGreaterThan 100
            $nameAudit.EmptyNames | Should -BeNullOrEmpty -Because 'XAML Name/x:Name attributes must not be blank'
            $nameAudit.Duplicates | Should -BeNullOrEmpty -Because 'XAML Name/x:Name attributes must be unique per WPF namescope'

            $runspace = [runspacefactory]::CreateRunspace()
            $runspace.ApartmentState = 'STA'
            $runspace.ThreadOptions = 'ReuseThread'
            $runspace.Open()
            $shell = [powershell]::Create()
            $shell.Runspace = $runspace
            try {
                [void]$shell.AddScript({
                    param($XmlDocument)
                    $ErrorActionPreference = 'Stop'
                    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
                    $nodeReader = New-Object System.Xml.XmlNodeReader $XmlDocument
                    $form = [Windows.Markup.XamlReader]::Load($nodeReader)
                    return [pscustomobject]@{
                        IsWindow          = ($form -is [System.Windows.Window])
                        HasTabNav         = ($null -ne $form.FindName('WPFTabNav'))
                        HasOfflineBanner  = ($null -ne $form.FindName('WPFOfflineBanner'))
                        HasDryRunBanner   = ($null -ne $form.FindName('WPFDryRunBanner'))
                        HasThemeButton    = ($null -ne $form.FindName('ThemeButton'))
                        HasToggleDryRun   = ($null -ne $form.FindName('WPFToggleDryRun'))
                        Title             = [string]$form.Title
                    }
                }).AddArgument($xmlDoc)

                $staResult = $shell.Invoke()
                $shell.HadErrors | Should -BeFalse -Because ($shell.Streams.Error | Out-String)
                $staResult.Count | Should -Be 1
                $staResult[0].IsWindow | Should -BeTrue
                $staResult[0].HasTabNav | Should -BeTrue
                $staResult[0].HasOfflineBanner | Should -BeTrue
                $staResult[0].HasDryRunBanner | Should -BeTrue
                $staResult[0].HasThemeButton | Should -BeTrue
                $staResult[0].HasToggleDryRun | Should -BeTrue
                $staResult[0].Title | Should -Match 'KaanUtil'
            } finally {
                $shell.Dispose()
                $runspace.Close()
                $runspace.Dispose()
            }
        }

        It 'completes live compiled WPF smoke launch in Windows PowerShell 5.1 (STA) with 0 unhandled errors' -Tag 'E2E', 'Tier1', 'F3' {
            if (-not $script:windowsPowerShell) {
                Set-ItResult -Skipped -Because 'powershell.exe (Windows PowerShell 5.1) is unavailable'
                return
            }

            $run = Invoke-E2ESmokeLaunch -EnginePath $script:windowsPowerShell -TimeoutSeconds 30

            $run.TimedOut | Should -BeFalse -Because "PS 5.1 smoke launch timed out. Stderr: $($run.Stderr)"
            $run.ExitCode | Should -Be 0 -Because "PS 5.1 exited $($run.ExitCode). Stderr: $($run.Stderr)"
            $run.Telemetry | Should -Not -BeNullOrEmpty -Because 'Smoke probe should write telemetry JSON'
            $run.Telemetry.TimedOut | Should -BeFalse
            $run.Telemetry.ContentRenderedDone | Should -BeTrue
            $run.Telemetry.TabReady | Should -BeTrue
            $run.Telemetry.FormTitle | Should -Match 'KaanUtil'
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
        }

        It 'completes live compiled WPF smoke launch in PowerShell 7+ (STA) with 0 unhandled errors' -Tag 'E2E', 'Tier1', 'F3' {
            if (-not $script:powerShellCore) {
                Set-ItResult -Skipped -Because 'pwsh.exe (PowerShell 7+) is unavailable'
                return
            }

            $run = Invoke-E2ESmokeLaunch -EnginePath $script:powerShellCore -TimeoutSeconds 30

            $run.TimedOut | Should -BeFalse -Because "PS 7+ smoke launch timed out. Stderr: $($run.Stderr)"
            $run.ExitCode | Should -Be 0 -Because "PS 7+ exited $($run.ExitCode). Stderr: $($run.Stderr)"
            $run.Telemetry | Should -Not -BeNullOrEmpty -Because 'Smoke probe should write telemetry JSON'
            $run.Telemetry.TimedOut | Should -BeFalse
            $run.Telemetry.ContentRenderedDone | Should -BeTrue
            $run.Telemetry.TabReady | Should -BeTrue
            $run.Telemetry.FormTitle | Should -Match 'KaanUtil'
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
        }

        It 'shows WPFOfflineBanner and lands on Tweaks tab on -Offline smoke launch with 0 unhandled errors' -Tag 'E2E', 'Tier1', 'F3' {
            $run = Invoke-E2ESmokeLaunch -EnginePath $script:primaryEngine -ScriptArguments @('-Offline') -TimeoutSeconds 30

            $run.TimedOut | Should -BeFalse -Because "Offline smoke launch timed out. Stderr: $($run.Stderr)"
            $run.ExitCode | Should -Be 0 -Because "Exited $($run.ExitCode). Stderr: $($run.Stderr)"
            $run.Telemetry | Should -Not -BeNullOrEmpty
            $run.Telemetry.Offline | Should -BeTrue
            $run.Telemetry.OfflineBannerVisibility | Should -Be 'Visible'
            $run.Telemetry.StartTab | Should -Be 'WPFTab2BT'
            $run.Telemetry.CurrentTab | Should -Be 'Tweaks'
            $run.Telemetry.TabReady | Should -BeTrue
            $run.Telemetry.Tab1Enabled | Should -BeFalse
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
        }

        It 'activates WPFDryRunBanner and DryRun state on -DryRun smoke launch with zero host mutation' -Tag 'E2E', 'Tier1', 'F3' {
            $before = Get-E2EHostFilesystemSnapshot -RepoRoot $script:repoRoot -HostLocalAppData $env:LOCALAPPDATA

            $run = Invoke-E2ESmokeLaunch -EnginePath $script:primaryEngine -ScriptArguments @('-DryRun') -TimeoutSeconds 30

            $after = Get-E2EHostFilesystemSnapshot -RepoRoot $script:repoRoot -HostLocalAppData $env:LOCALAPPDATA

            $run.TimedOut | Should -BeFalse -Because "DryRun smoke launch timed out. Stderr: $($run.Stderr)"
            $run.ExitCode | Should -Be 0 -Because "Exited $($run.ExitCode). Stderr: $($run.Stderr)"
            $run.Telemetry | Should -Not -BeNullOrEmpty
            $run.Telemetry.DryRun | Should -BeTrue
            $run.Telemetry.DryRunBannerVisibility | Should -Be 'Visible'
            $run.Telemetry.DryRunToggleChecked | Should -BeTrue
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
            $after.HostLogs | Should -Be $before.HostLogs
            $after.RepoLogs | Should -Be $before.RepoLogs
            $after.RepoRuntimeDirs | Should -Be $before.RepoRuntimeDirs
        }
    }

    Context 'Tier 2: Boundary & Corner Cases' -Tag 'Tier2' {

        It 'shows both Offline and DryRun banners on combined -Offline -DryRun launch in both PS 5.1 and PS 7+' -Tag 'E2E', 'Tier2', 'F3' {
            $engines = @($script:windowsPowerShell, $script:powerShellCore | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $engines.Count | Should -BeGreaterOrEqual 1

            foreach ($engine in $engines) {
                $run = Invoke-E2ESmokeLaunch -EnginePath $engine -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 30

                $run.TimedOut | Should -BeFalse -Because "Combined launch timed out on '$engine'. Stderr: $($run.Stderr)"
                $run.ExitCode | Should -Be 0 -Because "Combined launch exited $($run.ExitCode) on '$engine'. Stderr: $($run.Stderr)"
                $run.Telemetry | Should -Not -BeNullOrEmpty
                $run.Telemetry.TimedOut | Should -BeFalse
                $run.Telemetry.Offline | Should -BeTrue
                $run.Telemetry.DryRun | Should -BeTrue
                $run.Telemetry.OfflineBannerVisibility | Should -Be 'Visible'
                $run.Telemetry.DryRunBannerVisibility | Should -Be 'Visible'
                $run.Telemetry.DryRunToggleChecked | Should -BeTrue
                $run.Telemetry.CurrentTab | Should -Be 'Tweaks'
                $run.Telemetry.TabReady | Should -BeTrue
                [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
            }
        }

        It 'enforces loaded window MinWidth >= 960 and MinHeight >= 600' -Tag 'E2E', 'Tier2', 'F3' {
            $run = Invoke-E2ESmokeLaunch -EnginePath $script:primaryEngine -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 30

            $run.TimedOut | Should -BeFalse -Because $run.Stderr
            $run.ExitCode | Should -Be 0 -Because $run.Stderr
            $run.Telemetry | Should -Not -BeNullOrEmpty
            [double]$run.Telemetry.MinWidth | Should -BeGreaterOrEqual 960
            [double]$run.Telemetry.MinHeight | Should -BeGreaterOrEqual 600
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
        }

        It 'sets ThemeButton.Content at runtime to a valid icon glyph and not literal "N/A"' -Tag 'E2E', 'Tier2', 'F3' {
            $run = Invoke-E2ESmokeLaunch -EnginePath $script:primaryEngine -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 30

            $run.TimedOut | Should -BeFalse -Because $run.Stderr
            $run.ExitCode | Should -Be 0 -Because $run.Stderr
            $run.Telemetry | Should -Not -BeNullOrEmpty
            $run.Telemetry.ThemeButtonContent | Should -Not -BeNullOrEmpty
            $run.Telemetry.ThemeButtonContent | Should -Not -Be 'N/A'
            ([string]$run.Telemetry.ThemeButtonContent).Length | Should -Be 1
            [int]$run.Telemetry.ThemeButtonCodePoint | Should -BeGreaterOrEqual 0xE700
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
        }

        It 'exits cleanly within timeout when Add_Closing sees active $sync.ActiveJob with $sync.ForceClose = $true' -Tag 'E2E', 'Tier2', 'F3' {
            $run = Invoke-E2ESmokeLaunch -EnginePath $script:primaryEngine -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 30 -SimulateActiveJob

            $run.TimedOut | Should -BeFalse -Because "Closing with ActiveJob + ForceClose hung. Stderr: $($run.Stderr)"
            $run.ExitCode | Should -Be 0 -Because "Exited $($run.ExitCode). Stderr: $($run.Stderr)"
            $run.Telemetry | Should -Not -BeNullOrEmpty
            $run.Telemetry.TimedOut | Should -BeFalse
            $run.Telemetry.ActiveJobAtClose | Should -Be 'E2E-SimulatedActiveJob'
            $run.Telemetry.ForceCloseAtClose | Should -BeTrue
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
        }

        It 'captures all runtime logs and transcripts inside redirected LOCALAPPDATA with zero writes to repo root or live user profile' -Tag 'E2E', 'Tier2', 'F3' {
            $before = Get-E2EHostFilesystemSnapshot -RepoRoot $script:repoRoot -HostLocalAppData $env:LOCALAPPDATA
            $isolatedLocalAppData = Join-Path $TestDrive ('isolated_localappdata_' + [guid]::NewGuid().ToString('N'))

            $run = Invoke-E2ESmokeLaunch -EnginePath $script:primaryEngine -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 30 -LocalAppDataOverride $isolatedLocalAppData

            $after = Get-E2EHostFilesystemSnapshot -RepoRoot $script:repoRoot -HostLocalAppData $env:LOCALAPPDATA

            $run.TimedOut | Should -BeFalse -Because $run.Stderr
            $run.ExitCode | Should -Be 0 -Because $run.Stderr
            $run.Telemetry | Should -Not -BeNullOrEmpty
            [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0

            $redirectedLogDir = Join-Path $isolatedLocalAppData 'winutil\logs'
            Test-Path -LiteralPath $redirectedLogDir -PathType Container | Should -BeTrue
            $capturedLogs = @(Get-ChildItem -LiteralPath $redirectedLogDir -Filter 'winutil_*.log' -File)
            $capturedLogs.Count | Should -BeGreaterOrEqual 1
            $capturedLogs[0].Length | Should -BeGreaterThan 0
            ([string]$run.Telemetry.TranscriptPath).StartsWith($isolatedLocalAppData, [System.StringComparison]::OrdinalIgnoreCase) | Should -BeTrue

            $after.HostLogs | Should -Be $before.HostLogs
            $after.RepoLogs | Should -Be $before.RepoLogs
            $after.RepoRuntimeDirs | Should -Be $before.RepoRuntimeDirs
        }

        It 'completes live compiled WPF smoke launch without unhandled errors under forced tr-TR culture in PS 5.1 and PS 7+' -Tag 'E2E', 'Tier2', 'F3' {
            $engines = @(@($script:windowsPowerShell, $script:powerShellCore) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $engines.Count | Should -BeGreaterOrEqual 1

            foreach ($engine in $engines) {
                $run = Invoke-E2ESmokeLaunch -EnginePath $engine -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 30 -ForceCulture 'tr-TR'

                $run.TimedOut | Should -BeFalse -Because "tr-TR culture smoke launch timed out on '$engine'. Stderr: $($run.Stderr)"
                $run.ExitCode | Should -Be 0 -Because "tr-TR culture smoke launch exited $($run.ExitCode) on '$engine'. Stderr: $($run.Stderr)"
                $run.Telemetry | Should -Not -BeNullOrEmpty
                $run.Telemetry.TimedOut | Should -BeFalse
                $run.Telemetry.ContentRenderedDone | Should -BeTrue
                $run.Telemetry.TabReady | Should -BeTrue
                $run.Telemetry.CurrentTab | Should -Be 'Tweaks'
                $run.Telemetry.Offline | Should -BeTrue
                $run.Telemetry.DryRun | Should -BeTrue
                [int]$run.Telemetry.UIUnhandledErrors | Should -Be 0
            }
        }
    }
}

AfterAll {
    if (-not [string]::IsNullOrWhiteSpace($script:smokeIoRoot) -and (Test-Path -LiteralPath $script:smokeIoRoot -PathType Container)) {
        Remove-Item -LiteralPath $script:smokeIoRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
