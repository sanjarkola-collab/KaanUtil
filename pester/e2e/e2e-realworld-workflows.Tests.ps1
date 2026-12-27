#===========================================================================
# E2E Test Suite #6 - Tier 3 Pairwise Pipelines & Tier 4 Real-World Workflows
# Opaque-box Pester 5.8.0 verification for Windows PowerShell 5.1 & PowerShell 7+
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
    $script:utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $script:utf8Bom = New-Object System.Text.UTF8Encoding($true)
    $script:windowsPowerShell = (Get-Command -Name 'powershell.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $script:powerShellCore = (Get-Command -Name 'pwsh.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $script:primaryEngine = if ($script:powerShellCore) { $script:powerShellCore } else { $script:windowsPowerShell }

    $script:requiredFunctionFiles = @(
        'functions\private\Write-WinUtilLog.ps1',
        'functions\private\Write-KaanUiLog.ps1',
        'functions\private\Write-WinUtilErrorRecord.ps1',
        'functions\private\New-KaanResult.ps1',
        'functions\private\Test-KaanActionFailed.ps1',
        'functions\private\Test-KaanDryRunBlocked.ps1',
        'functions\private\Test-KaanAdminElevation.ps1',
        'functions\private\Unblock-KaanZoneIdentifier.ps1',
        'functions\private\Import-KaanAppxCompatModule.ps1',
        'functions\private\Remove-WinUtilAPPX.ps1',
        'functions\private\Remove-WinUtilProvisionedAPPX.ps1',
        'functions\private\Show-WinUtilMessage.ps1',
        'functions\private\Start-WinUtilJob.ps1',
        'functions\private\Step-WinUtilJob.ps1',
        'functions\private\Get-KaanCachedCimInstance.ps1',
        'functions\private\Invoke-KaanNativeTool.ps1',
        'functions\private\Resolve-KaanRegistryTarget.ps1',
        'functions\private\New-KaanRegistryKeyIfMissing.ps1',
        'functions\private\Remove-KaanRegistryValueLiteral.ps1',
        'functions\private\Set-KaanRegistryGuard.ps1',
        'functions\private\Set-KaanRegistry.ps1',
        'functions\private\Set-WinUtilRegistry.ps1',
        'functions\private\Set-WinUtilService.ps1',
        'functions\private\Set-KaanService.ps1',
        'functions\private\Get-KaanLegacyKeyMap.ps1',
        'functions\private\Resolve-KaanTweakId.ps1',
        'functions\private\Test-KaanAppxProtected.ps1',
        'functions\private\Test-KaanTweakOsCompatibility.ps1',
        'functions\private\Save-KaanTweakBackup.ps1',
        'functions\private\Invoke-KaanTweakFunction.ps1',
        'functions\private\Invoke-KaanTweakScript.ps1',
        'functions\private\Set-KaanComboTweakState.ps1',
        'functions\private\Clear-KaanTempFiles.ps1',
        'functions\private\Invoke-WinUtilTweaks.ps1',
        'functions\public\Get-KaanTweakDiffPreview.ps1',
        'functions\public\Invoke-KaanTweak.ps1',
        'functions\public\Undo-KaanTweak.ps1',
        'functions\public\Invoke-KaanDeclarativeTweak.ps1',
        'functions\public\Invoke-KaanCrysisTweak.ps1',
        'functions\public\Invoke-KaanSmartOptimizer.ps1',
        'functions\public\Set-KaanMpoState.ps1',
        'functions\public\Test-KaanPreflightCheck.ps1',
        'functions\public\Invoke-WPFRestoreTweakBackup.ps1'
    )

    foreach ($relFile in $script:requiredFunctionFiles) {
        $fullFile = Join-Path $script:repoRoot $relFile
        if (Test-Path -LiteralPath $fullFile -PathType Leaf) {
            . $fullFile
        }
    }

    # Conditionally dot-source M2/M3 functions if present in either private or public
    foreach ($dynamicName in @('Get-KaanSystemProfile.ps1', 'Get-KaanTweakCurrentState.ps1', 'Get-KaanBackupRoot.ps1')) {
        foreach ($scopeDir in @('functions\private', 'functions\public')) {
            $candidate = Join-Path (Join-Path $script:repoRoot $scopeDir) $dynamicName
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                . $candidate
            }
        }
    }

    function script:New-KaanConfigHashtable-E2E {
        $cfg = @{}
        $configDir = Join-Path $script:repoRoot 'config'
        foreach ($jsonFile in (Get-ChildItem -LiteralPath $configDir -File -Filter '*.json')) {
            $raw = [System.IO.File]::ReadAllText($jsonFile.FullName, [System.Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $cfg[$jsonFile.BaseName] = ($raw | ConvertFrom-Json)
            }
        }
        if ($cfg.ContainsKey('kaanconfig') -and -not $cfg.ContainsKey('crysisconfig')) { $cfg['crysisconfig'] = $cfg['kaanconfig'] }
        if ($cfg.ContainsKey('kaantweaks') -and -not $cfg.ContainsKey('crysistweaks')) { $cfg['crysistweaks'] = $cfg['kaantweaks'] }
        return $cfg
    }

    function script:New-KaanSyntheticProfile-E2E {
        param(
            [int]$BuildNumber = 26100,
            [string]$DisplayVersion = '24H2',
            [string]$EditionId = 'Core',
            [string]$EditionCategory = 'Home',
            [bool]$PartOfDomain = $false,
            [string]$Architecture = 'AMD64',
            [string]$CpuVendor = 'Intel',
            [string]$CpuName = 'Intel(R) Core(TM) i7-14700HX',
            [int]$Cores = 20,
            [int]$LogicalProcessors = 28,
            [bool]$IsIntelHybrid = $true,
            [bool]$IsNonHtHybrid = $false,
            [bool]$IsAmdX3d = $false,
            [bool]$IsAmdX3dDualCcd = $false,
            [bool]$HasAmd3dVCacheDriver = $false,
            [object[]]$GPUs = @(),
            [string]$DeviceKind = 'Laptop',
            [int[]]$ChassisTypes = @(10),
            [bool]$HasBattery = $true,
            [bool]$SupportsS0ModernStandby = $true,
            [bool]$SupportsS3Sleep = $false,
            [string]$OemVendor = 'ASUSTeK COMPUTER INC.',
            [double]$TotalGB = 16.0,
            [bool]$HasNVMe = $true,
            [bool]$HasSSD = $true,
            [bool]$HasHDD = $false,
            [bool]$IsAdmin = $false
        )

        return [PSCustomObject]@{
            OS = [PSCustomObject]@{
                IsWin10         = ($BuildNumber -lt 22000)
                IsWin11         = ($BuildNumber -ge 22000)
                BuildNumber     = $BuildNumber
                UBR             = 2605
                DisplayVersion  = $DisplayVersion
                EditionId       = $EditionId
                EditionCategory = $EditionCategory
                Architecture    = $Architecture
                PartOfDomain    = $PartOfDomain
                Is22H2Plus      = ($BuildNumber -ge 19045)
                Is24H2Plus      = ($BuildNumber -ge 26100)
            }
            CPU = [PSCustomObject]@{
                Vendor                = $CpuVendor
                Name                  = $CpuName
                Cores                 = $Cores
                LogicalProcessors     = $LogicalProcessors
                IsIntelHybrid         = $IsIntelHybrid
                IsNonHtHybrid         = $IsNonHtHybrid
                IsAmdX3d              = $IsAmdX3d
                IsAmdX3dDualCcd       = $IsAmdX3dDualCcd
                HasAmd3dVCacheDriver  = $HasAmd3dVCacheDriver
            }
            GPUs = @($GPUs)
            Chassis = [PSCustomObject]@{
                DeviceKind              = $DeviceKind
                ChassisTypes            = @($ChassisTypes)
                HasBattery              = $HasBattery
                SupportsS0ModernStandby = $SupportsS0ModernStandby
                SupportsS3Sleep         = $SupportsS3Sleep
                OemVendor               = $OemVendor
            }
            Memory = [PSCustomObject]@{
                TotalGB = $TotalGB
            }
            Storage = [PSCustomObject]@{
                HasNVMe = $HasNVMe
                HasSSD  = $HasSSD
                HasHDD  = $HasHDD
                Disks   = @()
            }
            PowerShell = [PSCustomObject]@{
                Edition = $PSVersionTable.PSEdition
                Version = $PSVersionTable.PSVersion.ToString()
                IsAdmin = $IsAdmin
            }
        }
    }

    function script:New-KaanThrowawayRegRoot-E2E {
        param([string]$Suffix = 'Test')
        $guid = [guid]::NewGuid().ToString('N')
        $regPath = "HKCU:\Software\KaanUtilE2ETest_${Suffix}_${guid}"
        New-Item -Path $regPath -Force | Out-Null
        [void]$script:throwawayRegPaths.Add($regPath)
        return $regPath
    }

    function script:Remove-KaanThrowawayRegRoot-E2E {
        param([string]$RegPath)
        if (-not [string]::IsNullOrWhiteSpace($RegPath)) {
            if (Test-Path -LiteralPath $RegPath) {
                Remove-Item -LiteralPath $RegPath -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    function script:Test-KaanUtf8BomAndCrlf-E2E {
        param([Parameter(Mandatory)][string]$Path)
        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        $text = [System.IO.File]::ReadAllText($Path, $script:utf8NoBom)
        $hasCrlf = $text.Contains("`r`n")
        $hasLoneLf = [regex]::IsMatch($text, '(?<!\r)\n')
        $hasLoneCr = [regex]::IsMatch($text, '\r(?!\n)')
        return [pscustomobject]@{
            HasBom    = $hasBom
            HasCrlf   = $hasCrlf
            HasLoneLf = $hasLoneLf
            HasLoneCr = $hasLoneCr
        }
    }

    function script:Get-KaanAstErrorCount-E2E {
        param(
            [Parameter(Mandatory)][string]$EnginePath,
            [Parameter(Mandatory)][string]$TargetPath
        )
        $scriptText = @'
$p = $env:KAAN_E2E_AST_TARGET
$tokens = $null
$errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tokens, [ref]$errors)
$errList = @($errors)
[pscustomobject]@{
    Count    = $errList.Count
    Messages = @($errList | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" })
} | ConvertTo-Json -Compress
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($scriptText))
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $EnginePath
        $psi.Arguments = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded"
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.CreateNoWindow = $true
        $psi.EnvironmentVariables['KAAN_E2E_AST_TARGET'] = $TargetPath

        $proc = [System.Diagnostics.Process]::Start($psi)
        try {
            $proc.StandardInput.Close()
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errText = $proc.StandardError.ReadToEnd()
            if (-not $proc.WaitForExit(30000)) {
                try { $proc.Kill() } catch { Write-Verbose 'AST kill skipped' }
                throw "AST parse timed out for $TargetPath on $EnginePath"
            }
            $outText = $outTask.GetAwaiter().GetResult()
            if ($proc.ExitCode -ne 0) {
                throw "AST parse process failed ($($proc.ExitCode)): $errText"
            }
            return ($outText.Trim() | ConvertFrom-Json)
        } finally {
            $proc.Dispose()
        }
    }

    function script:Invoke-KaanProcess-E2E {
        param(
            [Parameter(Mandatory)][string]$FileName,
            [Parameter(Mandatory)][string]$Arguments,
            [string]$WorkingDirectory = $script:repoRoot,
            [hashtable]$Environment = @{},
            [int]$TimeoutMs = 60000
        )

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FileName
        $psi.Arguments = $Arguments
        $psi.WorkingDirectory = $WorkingDirectory
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.CreateNoWindow = $true
        foreach ($entry in $Environment.GetEnumerator()) {
            if ($null -eq $entry.Value) {
                if ($psi.EnvironmentVariables.ContainsKey([string]$entry.Key)) {
                    $psi.EnvironmentVariables.Remove([string]$entry.Key)
                }
            } else {
                $psi.EnvironmentVariables[[string]$entry.Key] = [string]$entry.Value
            }
        }

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $proc = [System.Diagnostics.Process]::Start($psi)
        try {
            $proc.StandardInput.Close()
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errText = $proc.StandardError.ReadToEnd()
            if (-not $proc.WaitForExit($TimeoutMs)) {
                try { $proc.Kill() } catch { Write-Verbose 'Process kill skipped' }
                throw "Process timed out after ${TimeoutMs}ms: $FileName $Arguments"
            }
            $sw.Stop()
            $outText = $outTask.GetAwaiter().GetResult()
            return [pscustomobject]@{
                ExitCode  = $proc.ExitCode
                StdOut    = $outText
                StdErr    = $errText
                Combined  = ($outText + "`r`n" + $errText)
                ElapsedMs = $sw.ElapsedMilliseconds
            }
        } finally {
            $proc.Dispose()
        }
    }

    function script:Get-KaanHostSnapshot-E2E {
        param(
            [Parameter(Mandatory)][string]$RepoRoot,
            [Parameter(Mandatory)][string]$HostLocalAppData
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
            $cand = Join-Path $RepoRoot $rel
            if (Test-Path -LiteralPath $cand) { $repoRuntimeDirs += $cand }
        }
        return [pscustomobject]@{
            HostLogs        = $hostLogs
            RepoLogs        = $repoLogs
            RepoRuntimeDirs = $repoRuntimeDirs
        }
    }

    function script:New-KaanSmokeBuildCopy-E2E {
        param(
            [Parameter(Mandatory)][string]$Name,
            [switch]$PatchSmokeHooks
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
        foreach ($optionalRel in @('tools\autounattend.xml', 'tools\DriverManager.ps1', 'assets\KaanProfile.ps1', 'assets\offline\manifest.json', 'README.md')) {
            $src = Join-Path $script:repoRoot $optionalRel
            if (Test-Path -LiteralPath $src -PathType Leaf) {
                $dst = Join-Path $copyRoot $optionalRel
                $dstParent = Split-Path -Parent $dst
                if (-not (Test-Path -LiteralPath $dstParent -PathType Container)) {
                    New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
                }
                Copy-Item -LiteralPath $src -Destination $dst -Force
            }
        }

        if ($PatchSmokeHooks) {
            $startPath = Join-Path $copyRoot 'scripts\start.ps1'
            $startText = [System.IO.File]::ReadAllText($startPath, [System.Text.Encoding]::UTF8)
            $elevationPattern = '(?m)^([ \t]*)if\s*\(\s*!\(\[Security\.Principal\.WindowsPrincipal\]\[Security\.Principal\.WindowsIdentity\]::GetCurrent\(\)\)\.IsInRole\(\[Security\.Principal\.WindowsBuiltInRole\]::Administrator\)\s*\)\s*\{'
            $elevationMatches = [regex]::Matches($startText, $elevationPattern)
            if ($elevationMatches.Count -ne 1) {
                throw "Expected 1 elevation gate in '$startPath', found $($elevationMatches.Count)."
            }
            $patchedStartText = [regex]::Replace($startText, $elevationPattern, '$1if ($false) { # E2E smoke elevation bypass')
            $patchedStartText = ($patchedStartText -replace "`r`n|`r|`n", "`r`n")
            [System.IO.File]::WriteAllText($startPath, $patchedStartText, $script:utf8Bom)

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
            while (($null -ne $showDialogNode.Parent) -and -not (($showDialogNode.Parent -is [System.Management.Automation.Language.StatementBlockAst]) -or ($showDialogNode.Parent -is [System.Management.Automation.Language.NamedBlockAst]))) {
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
            if ($null -ne $sync.TabBuildState) {
                if (($sync.currentTab -and $sync.TabBuildState[$sync.currentTab] -eq 'Ready') -or
                    ($sync.StartTab -and $sync.TabBuildState[$sync.StartTab] -eq 'Ready')) {
                    $tabStateReady = $true
                }
            }
            $renderedDone = ($sync['E2EContentRenderedDone'] -eq $true)
            $timedOut = ($e2eSmokeStopwatch.Elapsed.TotalSeconds -ge 40)
            if (($renderedDone -and $tabStateReady) -or $timedOut) {
                $timerSender.Stop()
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
            [System.IO.File]::WriteAllText($uiPath, $patchedUiText, $script:utf8Bom)
        }

        $compileOutput = & $script:primaryEngine -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $copyRoot 'Compile.ps1') 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Compile.ps1 failed ($LASTEXITCODE):`n$($compileOutput | Out-String)"
        }
        $compiledFile = Join-Path $copyRoot 'output\KaanUtil.ps1'
        if (-not (Test-Path -LiteralPath $compiledFile -PathType Leaf)) {
            throw "Compiled output missing at '$compiledFile'."
        }

        return [pscustomobject]@{
            BuildRoot    = $copyRoot
            CompiledPath = $compiledFile
        }
    }

    function script:Read-KaanSharedTextFile-E2E {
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

    function script:Invoke-KaanSmokeLaunch-E2E {
        param(
            [Parameter(Mandatory)][string]$EnginePath,
            [Parameter(Mandatory)][string]$CompiledPath,
            [string[]]$ScriptArguments = @(),
            [int]$TimeoutSeconds = 50
        )
        $runDir = Join-Path $TestDrive ('smoke_run_' + [guid]::NewGuid().ToString('N'))
        $localAppDataDir = Join-Path $runDir 'LocalAppData'
        $tempDir = Join-Path $runDir 'Temp'
        $smokeOutPath = Join-Path $runDir 'smoke-telemetry.json'

        if ([string]::IsNullOrWhiteSpace($script:smokeIoRoot)) {
            $script:smokeIoRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('kaan_e2e_rw_io_' + [guid]::NewGuid().ToString('N'))
        }
        $ioRunDir = Join-Path $script:smokeIoRoot ('run_' + [guid]::NewGuid().ToString('N'))
        $stdoutPath = Join-Path $ioRunDir 'stdout.log'
        $stderrPath = Join-Path $ioRunDir 'stderr.log'

        New-Item -ItemType Directory -Path $runDir, $localAppDataDir, $tempDir, $ioRunDir -Force | Out-Null

        $argTokens = @(
            '-NoLogo',
            '-NoProfile',
            '-NonInteractive',
            '-STA',
            '-ExecutionPolicy', 'Bypass',
            '-File', ('"' + $CompiledPath + '"')
        ) + $ScriptArguments

        $envKeys = @('LOCALAPPDATA', 'TEMP', 'TMP', 'KAAN_E2E_SMOKE_OUT')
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
                try { $proc.Kill() } catch { Write-Verbose 'Smoke kill skipped' }
                $proc.WaitForExit(5000) | Out-Null
                $exitCode = -1
            } else {
                $proc.WaitForExit()
                $exitCode = [int]$proc.ExitCode
            }
        } finally {
            $proc.Dispose()
        }

        $stdout = Read-KaanSharedTextFile-E2E -Path $stdoutPath
        $stderr = Read-KaanSharedTextFile-E2E -Path $stderrPath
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
            LocalAppDataDir = $localAppDataDir
        }
    }

    $script:smokeIoRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('kaan_e2e_rw_io_' + [guid]::NewGuid().ToString('N'))
    $script:smokeBuild = New-KaanSmokeBuildCopy-E2E -Name 'shared-smoke-build' -PatchSmokeHooks
}

Describe 'E2E Real-World Workflows and Pairwise Pipelines' -Tag 'E2E' {

    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        $script:savedLocalAppData = $env:LOCALAPPDATA
        $script:savedTemp = $env:TEMP
        $script:savedTmp = $env:TMP
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        $script:savedUiCulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture

        $script:runIsolDir = Join-Path $TestDrive ('iso_' + [guid]::NewGuid().ToString('N'))
        $script:runLocalAppData = Join-Path $script:runIsolDir 'LocalAppData'
        $script:runTempDir = Join-Path $script:runIsolDir 'Temp'
        $script:runLogDir = Join-Path $script:runLocalAppData 'winutil\logs'
        New-Item -ItemType Directory -Path $script:runIsolDir, $script:runLocalAppData, $script:runTempDir, $script:runLogDir -Force | Out-Null

        $env:LOCALAPPDATA = $script:runLocalAppData
        $env:TEMP = $script:runTempDir
        $env:TMP = $script:runTempDir
        $script:KaanCimCache = $null
        $script:KaanSystemProfileCache = $null
        $script:WinUtilLogPath = $null
        $script:throwawayRegPaths = New-Object 'System.Collections.Generic.List[string]'

        Set-Variable -Name 'sync' -Scope Global -Value ([System.Collections.Hashtable]::Synchronized(@{
            configs        = (New-KaanConfigHashtable-E2E)
            KaanRoot       = $script:repoRoot
            winutildir     = (Join-Path $script:runLocalAppData 'winutil')
            logPath        = (Join-Path $script:runLogDir 'e2e-session.log')
            DryRun         = $false
            Offline        = $false
            IsLocalCompile = $true
            LoggedErrors   = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
        }))
    }

    AfterEach {
        foreach ($regPath in @($script:throwawayRegPaths)) {
            Remove-KaanThrowawayRegRoot-E2E -RegPath $regPath
        }
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:savedUiCulture
        $env:LOCALAPPDATA = $script:savedLocalAppData
        $env:TEMP = $script:savedTemp
        $env:TMP = $script:savedTmp
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
        $script:KaanCimCache = $null
        $script:KaanSystemProfileCache = $null
        $script:WinUtilLogPath = $null
    }

    Context 'Tier 3: Pairwise Cross-Feature Pipelines' -Tag 'Tier3' {

    It 'Pipeline 1 (F5 x F6): Laptop S0 Intel Hybrid + NVIDIA dGPU profile resolves dynamic GPU class key, blocks laptop-unsafe tweaks, and feeds safe SmartOptimizer recommendations' -Tag 'E2E', 'Tier3', 'F5', 'F6' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'M2 must implement Get-KaanSystemProfile per PROJECT.md'

        $dgpuClassKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0001'
        $igpuClassKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0000'
        $mockLaptop = New-KaanSyntheticProfile-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Core' -EditionCategory 'Home' `
            -CpuVendor 'Intel' -CpuName 'Intel(R) Core(TM) i7-14700HX' -Cores 20 -LogicalProcessors 28 -IsIntelHybrid $true `
            -DeviceKind 'Laptop' -ChassisTypes @(10) -HasBattery $true -SupportsS0ModernStandby $true -SupportsS3Sleep $false -OemVendor 'ASUSTeK COMPUTER INC.' -TotalGB 16.0 `
            -GPUs @(
                [PSCustomObject]@{
                    Name                = 'Intel(R) UHD Graphics'
                    Vendor              = 'Intel'
                    PciVendorId         = '8086'
                    PnpDeviceId         = 'PCI\VEN_8086&DEV_A788&SUBSYS_12341043&REV_04\3&11583659&0&10'
                    DisplayClassKeyPath = $igpuClassKey
                    DedicatedVramBytes  = 134217728L
                    IsDiscrete          = $false
                    IsPrimary           = $false
                },
                [PSCustomObject]@{
                    Name                = 'NVIDIA GeForce RTX 4070 Laptop GPU'
                    Vendor              = 'NVIDIA'
                    PciVendorId         = '10DE'
                    PnpDeviceId         = 'PCI\VEN_10DE&DEV_2820&SUBSYS_12341043&REV_A1\4&1A2B3C4D&0&0008'
                    DisplayClassKeyPath = $dgpuClassKey
                    DedicatedVramBytes  = 8589934592L
                    IsDiscrete          = $true
                    IsPrimary           = $true
                }
            )

        $sysProfile = Get-KaanSystemProfile -MockProfile $mockLaptop -Refresh
        $sysProfile | Should -Not -BeNullOrEmpty
        $sysProfile.Chassis.DeviceKind | Should -Be 'Laptop'
        $sysProfile.Chassis.SupportsS0ModernStandby | Should -BeTrue
        $sysProfile.Chassis.SupportsS3Sleep | Should -BeFalse
        $sysProfile.CPU.Vendor | Should -Be 'Intel'
        $sysProfile.CPU.IsIntelHybrid | Should -BeTrue

        $primaryGpu = @($sysProfile.GPUs | Where-Object { $_.IsPrimary -eq $true }) | Select-Object -First 1
        $primaryGpu | Should -Not -BeNullOrEmpty
        $primaryGpu.Vendor | Should -Be 'NVIDIA'
        $primaryGpu.IsDiscrete | Should -BeTrue
        $primaryGpu.DisplayClassKeyPath | Should -Match '\\\{4d36e968-e325-11ce-bfc1-08002be10318\}\\0001$'

        $desktopOnlyEntry = [PSCustomObject]@{ Content = 'Desktop Ultimate Plan'; RequiredChassis = @('Desktop') }
        $s3Entry = [PSCustomObject]@{ Content = 'S3 Classic Sleep'; RequiresS3 = $true }
        $ramLimitedEntry = [PSCustomObject]@{ Content = 'SvcHost <=12GB'; MaxRamGB = 12 }

        $desktopCompat = Test-KaanTweakOsCompatibility -TweakEntry $desktopOnlyEntry -TweakKey 'E2E_DesktopOnly' -SystemProfile $sysProfile
        $desktopCompat.PSObject.Properties['IsCompatible'] | Should -Not -BeNullOrEmpty -Because 'M2 Test-KaanTweakOsCompatibility must expose IsCompatible'
        $desktopCompat.PSObject.Properties['IsConditionBlocked'] | Should -Not -BeNullOrEmpty -Because 'M2 Test-KaanTweakOsCompatibility must expose IsConditionBlocked'
        $desktopCompat.IsCompatible | Should -BeFalse
        $desktopCompat.IsConditionBlocked | Should -BeTrue
        [string]::IsNullOrWhiteSpace([string]$desktopCompat.Reason) | Should -BeFalse

        $s3Compat = Test-KaanTweakOsCompatibility -TweakEntry $s3Entry -TweakKey 'WPFToggleS3Sleep' -SystemProfile $sysProfile
        $s3Compat.IsCompatible | Should -BeFalse
        $s3Compat.IsConditionBlocked | Should -BeTrue

        $ramCompat = Test-KaanTweakOsCompatibility -TweakEntry $ramLimitedEntry -TweakKey 'E2E_SvcHost12' -SystemProfile $sysProfile
        $ramCompat.IsCompatible | Should -BeFalse
        $ramCompat.IsConditionBlocked | Should -BeTrue

        Mock Get-KaanCachedCimInstance {
            param($ClassName)
            switch ($ClassName) {
                'Win32_OperatingSystem' { return @([pscustomobject]@{ Caption = 'Microsoft Windows 11 Home' }) }
                'Win32_Processor' { return @([pscustomobject]@{ Name = 'Intel(R) Core(TM) i7-14700HX'; NumberOfCores = 20; NumberOfLogicalProcessors = 28 }) }
                'Win32_SystemEnclosure' { return @([pscustomobject]@{ ChassisTypes = @(10) }) }
                'Win32_VideoController' {
                    return @(
                        [pscustomobject]@{ Name = 'Intel(R) UHD Graphics'; PNPDeviceID = 'PCI\VEN_8086&DEV_A788\3&11583659&0&10' },
                        [pscustomobject]@{ Name = 'NVIDIA GeForce RTX 4070 Laptop GPU'; PNPDeviceID = 'PCI\VEN_10DE&DEV_2820\4&1A2B3C4D&0&0008' }
                    )
                }
                default { return @() }
            }
        }
        Mock Get-CimInstance { @([pscustomobject]@{ EstimatedChargeRemaining = 95 }) }

        $optResult = Invoke-KaanSmartOptimizer -DryRun
        $optResult | Should -Not -BeNullOrEmpty
        $optResult.IsLaptop | Should -BeTrue
        $optResult.IsHybridCpu | Should -BeTrue
        $optResult.GpuVendors | Should -Contain 'NVIDIA'
        @($optResult.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksDisableMpo' -Because 'M3 must remove non-existent WPFTweaksDisableMpo from SmartOptimizer'
        @($optResult.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksDisableCpuParking'
        @($optResult.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksPowerThrottling'
    }

    It 'Pipeline 2 (F6 x F7): Compatibility gate, Scan-First probe, read-only Diff Preview, and Atomic LIFO Backup/Restore round-trip over isolated HKCU keys' -Tag 'E2E', 'Tier3', 'F6', 'F7' {
        (Get-Command -Name 'Get-KaanTweakCurrentState' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'M2/M3 must implement Get-KaanTweakCurrentState per PROJECT.md'

        $regRoot = New-KaanThrowawayRegRoot-E2E -Suffix 'Pipe2'
        Set-ItemProperty -LiteralPath $regRoot -Name 'PreExistingDword' -Value 1 -Type DWord -Force
        Set-ItemProperty -LiteralPath $regRoot -Name 'SharedOrder' -Value 10 -Type DWord -Force

        $tweakA = [PSCustomObject]@{
            Content    = 'E2E Pipe2 Tweak A'
            Risk       = 'safe'
            Reversible = $true
            registry   = @(
                [PSCustomObject]@{ Path = $regRoot; Name = 'PreExistingDword'; Value = '0'; Type = 'DWord'; OriginalValue = '1' },
                [PSCustomObject]@{ Path = $regRoot; Name = 'AbsentString'; Value = 'KaanApplied'; Type = 'String'; OriginalValue = '<RemoveEntry>' },
                [PSCustomObject]@{ Path = $regRoot; Name = 'SharedOrder'; Value = '20'; Type = 'DWord'; OriginalValue = '10' }
            )
        }
        $tweakB = [PSCustomObject]@{
            Content    = 'E2E Pipe2 Tweak B'
            Risk       = 'safe'
            Reversible = $true
            registry   = @(
                [PSCustomObject]@{ Path = $regRoot; Name = 'SharedOrder'; Value = '30'; Type = 'DWord'; OriginalValue = '20' }
            )
        }
        $tweakBlocked = [PSCustomObject]@{
            Content    = 'E2E Pipe2 Blocked Tweak'
            Risk       = 'caution'
            MinBuild   = 99999
            Reversible = $true
            registry   = @(
                [PSCustomObject]@{ Path = $regRoot; Name = 'BlockedValue'; Value = '1'; Type = 'DWord'; OriginalValue = '<RemoveEntry>' }
            )
        }
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2E_Pipe2_A' -Value $tweakA -Force
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2E_Pipe2_B' -Value $tweakB -Force
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2E_Pipe2_Blocked' -Value $tweakBlocked -Force

        # 1. Scan-First before apply -> NotApplied for allowed, Blocked for build-gated
        (Get-KaanTweakCurrentState -TweakEntry $tweakA) | Should -Be 'NotApplied'
        (Get-KaanTweakCurrentState -TweakEntry $tweakBlocked -TweakKey 'E2E_Pipe2_Blocked') | Should -Be 'Blocked'

        # 2. Read-only Diff Preview -> WillApply=2, IncompatibleOs=1 and zero HKCU mutation
        $diffBefore = Get-KaanTweakDiffPreview -TweakKeys @('E2E_Pipe2_A', 'E2E_Pipe2_B', 'E2E_Pipe2_Blocked')
        $diffBefore.Summary.WillApply | Should -Be 2
        $diffBefore.Summary.IncompatibleOs | Should -Be 1
        (Get-ItemProperty -LiteralPath $regRoot -Name 'PreExistingDword').PreExistingDword | Should -Be 1
        (Get-ItemProperty -LiteralPath $regRoot -Name 'AbsentString' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Get-ItemProperty -LiteralPath $regRoot -Name 'SharedOrder').SharedOrder | Should -Be 10

        # 3. Atomic Backup -> captures OriginalValue, OriginalKind, Existed/__ABSENT__, Steps[] LIFO, and companion .reg export
        $backupDir = Join-Path $TestDrive 'pipe2_backups'
        $backupRes = Save-KaanTweakBackup -TweakKeys @('E2E_Pipe2_A', 'E2E_Pipe2_B') -BackupDir $backupDir
        $backupRes.Success | Should -BeTrue
        Test-Path -LiteralPath $backupRes.Path -PathType Leaf | Should -BeTrue
        $backupRes.RegExportPath | Should -Not -BeNullOrEmpty
        Test-Path -LiteralPath $backupRes.RegExportPath -PathType Leaf | Should -BeTrue
        @(Get-ChildItem -LiteralPath $backupDir -Filter '*.tmp' -ErrorAction SilentlyContinue).Count | Should -Be 0

        $envelope = ([System.IO.File]::ReadAllText($backupRes.Path, $script:utf8NoBom)) | ConvertFrom-Json
        $statePayload = ([string]$envelope.StateJson) | ConvertFrom-Json
        $statePayload.PSObject.Properties['Steps'] | Should -Not -BeNullOrEmpty -Because 'M2 atomic revert ledger must record ordered Steps[] with Index, OriginalKind, and Existed'
        @($statePayload.Steps).Count | Should -BeGreaterOrEqual 3
        $preStep = @($statePayload.Steps | Where-Object { $_.Target -like '*PreExistingDword' }) | Select-Object -First 1
        $preStep | Should -Not -BeNullOrEmpty
        $preStep.OriginalKind | Should -Be 'DWord'
        [int]$preStep.OriginalValue | Should -Be 1
        $preStep.Existed | Should -BeTrue
        $absentStep = @($statePayload.Steps | Where-Object { $_.Target -like '*AbsentString' }) | Select-Object -First 1
        $absentStep | Should -Not -BeNullOrEmpty
        $absentStep.Existed | Should -BeFalse

        # 4. Apply tweaks -> live values updated, BlockedValue untouched, & Scan-First reports Applied
        (Invoke-KaanTweak -TweakId 'E2E_Pipe2_A') | Should -BeTrue
        (Get-KaanTweakCurrentState -TweakEntry $tweakA) | Should -Be 'Applied'
        (Invoke-KaanTweak -TweakId 'E2E_Pipe2_B') | Should -BeTrue
        (Invoke-KaanTweak -TweakId 'E2E_Pipe2_Blocked') | Should -BeTrue
        (Get-ItemProperty -LiteralPath $regRoot -Name 'BlockedValue' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Get-ItemProperty -LiteralPath $regRoot -Name 'PreExistingDword').PreExistingDword | Should -Be 0
        (Get-ItemProperty -LiteralPath $regRoot -Name 'AbsentString').AbsentString | Should -Be 'KaanApplied'
        (Get-ItemProperty -LiteralPath $regRoot -Name 'SharedOrder').SharedOrder | Should -Be 30
        (Get-KaanTweakCurrentState -TweakEntry $tweakB) | Should -Be 'Applied'

        # 5. Atomic LIFO Restore -> reverts PreExisting, deletes __ABSENT__, returns SharedOrder to 10
        $restoreRes = Restore-KaanTweakBackup -BackupPath $backupRes.Path
        $restoreRes.Success | Should -BeTrue
        (Get-ItemProperty -LiteralPath $regRoot -Name 'PreExistingDword').PreExistingDword | Should -Be 1
        (Get-ItemProperty -LiteralPath $regRoot -Name 'AbsentString' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Get-ItemProperty -LiteralPath $regRoot -Name 'SharedOrder').SharedOrder | Should -Be 10
        (Get-KaanTweakCurrentState -TweakEntry $tweakA) | Should -Be 'NotApplied'
    }

    It 'Pipeline 3 (F6 x F8): Cross-shell Turkish locale (tr-TR) tweak ID resolution, DryRun diff preview, and invocation with I/i casing' -Tag 'E2E', 'Tier3', 'F6', 'F8' {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')

        $testInputs = @(
            @{ Input = 'disabletelemetry'; ExpectedKey = 'WPFTweaksTelemetry' },
            @{ Input = 'DISABLETELEMETRY'; ExpectedKey = 'WPFTweaksTelemetry' },
            @{ Input = 'wpftweakstelemetry'; ExpectedKey = 'WPFTweaksTelemetry' },
            @{ Input = 'installsysmon'; ExpectedKey = 'WPFCrysisKaanSysmon' },
            @{ Input = 'INSTALLSYSMON'; ExpectedKey = 'WPFCrysisKaanSysmon' },
            @{ Input = 'WPFTweaksDisableMpo'; ExpectedKey = 'WPFMultiplaneOverlay' }
        )

        foreach ($item in $testInputs) {
            $resolved = @(Resolve-KaanTweakId -TweakId $item.Input)
            $resolved.Count | Should -Be 1 -Because "Failed to resolve '$($item.Input)' under tr-TR culture"
            $resolved[0].Key | Should -Be $item.ExpectedKey
        }

        $diff = Get-KaanTweakDiffPreview -TweakKeys @('WPFTweaksTelemetry', 'WPFMultiplaneOverlay')
        $diff.Summary.Total | Should -Be 2
        [string]::IsNullOrWhiteSpace($diff.SummaryText) | Should -BeFalse

        (Invoke-KaanTweak -TweakId 'DISABLETELEMETRY' -DryRun) | Should -BeTrue

        $engines = @($script:windowsPowerShell, $script:powerShellCore | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $engines.Count | Should -BeGreaterOrEqual 1

        $childScript = @'
$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
$repo = $env:KAAN_E2E_REPO_ROOT
. (Join-Path $repo 'functions\private\Get-KaanLegacyKeyMap.ps1')
. (Join-Path $repo 'functions\private\Resolve-KaanTweakId.ps1')
. (Join-Path $repo 'functions\private\Test-KaanTweakOsCompatibility.ps1')
. (Join-Path $repo 'functions\public\Get-KaanTweakDiffPreview.ps1')
$cfg = @{}
foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $repo 'config') -File -Filter '*.json')) {
    $raw = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    if (-not [string]::IsNullOrWhiteSpace($raw)) { $cfg[$f.BaseName] = ($raw | ConvertFrom-Json) }
}
if ($cfg.ContainsKey('kaanconfig') -and -not $cfg.ContainsKey('crysisconfig')) { $cfg['crysisconfig'] = $cfg['kaanconfig'] }
if ($cfg.ContainsKey('kaantweaks') -and -not $cfg.ContainsKey('crysistweaks')) { $cfg['crysistweaks'] = $cfg['kaantweaks'] }
$global:sync = [System.Collections.Hashtable]::Synchronized(@{ configs = $cfg })
$r1 = @(Resolve-KaanTweakId -TweakId 'DISABLETELEMETRY')
$r2 = @(Resolve-KaanTweakId -TweakId 'installsysmon')
$diff = Get-KaanTweakDiffPreview -TweakKeys @($r1[0].Key)
$pipe3Out = [pscustomobject]@{
    R1Key     = $r1[0].Key
    R2Key     = $r2[0].Key
    DiffTotal = $diff.Summary.Total
} | ConvertTo-Json -Compress
[System.IO.File]::WriteAllText($env:KAAN_E2E_PIPE3_OUT, $pipe3Out, (New-Object System.Text.UTF8Encoding($false)))
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childScript))
        foreach ($eng in $engines) {
            $pipe3OutPath = Join-Path $TestDrive ('pipe3_out_' + [guid]::NewGuid().ToString('N') + '.json')
            $procRes = Invoke-KaanProcess-E2E -FileName $eng -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" -Environment @{ KAAN_E2E_REPO_ROOT = $script:repoRoot; KAAN_E2E_PIPE3_OUT = $pipe3OutPath }
            $procRes.ExitCode | Should -Be 0 -Because "tr-TR child run failed on $eng`: $($procRes.Combined)"
            Test-Path -LiteralPath $pipe3OutPath -PathType Leaf | Should -BeTrue
            $parsed = ([System.IO.File]::ReadAllText($pipe3OutPath, $script:utf8NoBom)) | ConvertFrom-Json
            $parsed.R1Key | Should -Be 'WPFTweaksTelemetry'
            $parsed.R2Key | Should -Be 'WPFCrysisKaanSysmon'
            [int]$parsed.DiffTotal | Should -Be 1
        }
    }

    It 'Pipeline 4 (F2 x F3 x F4): Isolated TestDrive build compiles cleanly, passes XAML/UI wiring audit, and launches with 0 unhandled UI errors' -Tag 'E2E', 'Tier3', 'F2', 'F3', 'F4' {
        $compiledPath = $script:smokeBuild.CompiledPath
        $fmt = Test-KaanUtf8BomAndCrlf-E2E -Path $compiledPath
        $fmt.HasBom | Should -BeTrue
        $fmt.HasCrlf | Should -BeTrue
        $fmt.HasLoneLf | Should -BeFalse

        $headerLines = [System.IO.File]::ReadAllLines($compiledPath) | Select-Object -First 2
        $headerLines[0] | Should -Match '^# KaanCompileInputs: functions=\d+;config=\d+;locales=\d+$'
        $headerLines[1] | Should -Match '^# KaanCompileHash: [0-9A-F]{16}$'

        # UI XAML & Theme / Branding / Wiring Checks (R3, M4 contracts)
        $xamlPath = Join-Path $script:repoRoot 'xaml\inputXML.xaml'
        $xamlText = [System.IO.File]::ReadAllText($xamlPath, [System.Text.Encoding]::UTF8)
        $xmlDoc = [xml]$xamlText

        $themeBtn = $xmlDoc.SelectSingleNode('//*[@Name="ThemeButton"]')
        $themeBtn | Should -Not -BeNullOrEmpty
        $themeBtn.GetAttribute('Content') | Should -Not -Be 'N/A' -Because 'M4 must replace literal N/A ThemeButton content in XAML'

        $themesJson = ([System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'config\themes.json'), [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
        [string]$themesJson.shared.GroupBorderBackgroundColor | Should -Not -Be '#232629' -Because 'M4 must fix dark GroupBorderBackgroundColor leaking into Light theme'

        $xamlText | Should -Not -Match 'CrysisConfig|CrysisTweaks|KAAN PRO' -Because 'M4 must remove CrysisConfig/CrysisTweaks branding from UI XAML'
        $xamlText | Should -Not -Match 'VirtualizingStackPanel\.IsVirtualizing' -Because 'M4 must remove invalid IsVirtualizing attributes on Grid-wrapping ScrollViewers'
        Test-Path -LiteralPath (Join-Path $script:repoRoot 'README.md') -PathType Leaf | Should -BeTrue

        $tabNav = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFTab.ps1'), [System.Text.Encoding]::UTF8)
        $tabNav | Should -Match 'WPFTab6BT'
        $xamlText | Should -Match 'Name="WPFAppxRemoval"'
        $xamlText | Should -Match 'Name="WPFBackToTweaks"'

        $smoke = Invoke-KaanSmokeLaunch-E2E -EnginePath $script:primaryEngine -CompiledPath $compiledPath -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 50
        $smoke.TimedOut | Should -BeFalse -Because $smoke.Stderr
        $smoke.ExitCode | Should -Be 0 -Because $smoke.Stderr
        $smoke.Telemetry | Should -Not -BeNullOrEmpty
        [int]$smoke.Telemetry.UIUnhandledErrors | Should -Be 0
        [double]$smoke.Telemetry.MinWidth | Should -BeGreaterOrEqual 960
        $smoke.Telemetry.ThemeButtonContent | Should -Not -Be 'N/A'
        $smoke.Telemetry.TabReady | Should -BeTrue
    }

    It 'Pipeline 5 (F5 x F8): Live read-only Get-KaanSystemProfile and Test-KaanPreflightCheck produce consistent schema under tr-TR across PS 5.1 and PS 7+' -Tag 'E2E', 'Tier3', 'F5', 'F8' {
        $engines = @($script:windowsPowerShell, $script:powerShellCore | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $engines.Count | Should -BeGreaterOrEqual 1

        $probeScript = @'
$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
$repo = $env:KAAN_E2E_REPO_ROOT
foreach ($rel in @(
    'functions\private\Write-WinUtilLog.ps1',
    'functions\private\Write-KaanUiLog.ps1',
    'functions\private\Get-KaanCachedCimInstance.ps1',
    'functions\private\Test-KaanAdminElevation.ps1',
    'functions\private\Unblock-KaanZoneIdentifier.ps1',
    'functions\private\Test-KaanTweakOsCompatibility.ps1',
    'functions\public\Get-KaanSystemProfile.ps1',
    'functions\public\Test-KaanPreflightCheck.ps1'
)) {
    . (Join-Path $repo $rel)
}
$global:sync = [System.Collections.Hashtable]::Synchronized(@{
    KaanRoot     = $repo
    DryRun       = $true
    LoggedErrors = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
})
$p = Get-KaanSystemProfile -Refresh
$pre = Test-KaanPreflightCheck -DryRun
$summary = [pscustomobject]@{
    BuildNumber  = [int]$p.OS.BuildNumber
    Edition      = [string]$p.OS.EditionCategory
    CpuVendor    = [string]$p.CPU.Vendor
    DeviceKind   = [string]$p.Chassis.DeviceKind
    TotalGB      = [double]$p.Memory.TotalGB
    GpuCount     = @($p.GPUs).Count
    PsEdition    = [string]$p.PowerShell.Edition
    PreflightOk  = [bool]$pre.Passed
} | ConvertTo-Json -Compress
[System.IO.File]::WriteAllText($env:KAAN_E2E_PIPE5_OUT, $summary, (New-Object System.Text.UTF8Encoding($false)))
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($probeScript))
        $results = New-Object 'System.Collections.Generic.List[object]'

        foreach ($eng in $engines) {
            $pipe5OutPath = Join-Path $TestDrive ('pipe5_out_' + [guid]::NewGuid().ToString('N') + '.json')
            $procRes = Invoke-KaanProcess-E2E -FileName $eng -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" -Environment @{ KAAN_E2E_REPO_ROOT = $script:repoRoot; KAAN_E2E_PIPE5_OUT = $pipe5OutPath }
            $procRes.ExitCode | Should -Be 0 -Because "Pipeline 5 failed on $eng`: $($procRes.Combined)"
            Test-Path -LiteralPath $pipe5OutPath -PathType Leaf | Should -BeTrue
            $obj = ([System.IO.File]::ReadAllText($pipe5OutPath, $script:utf8NoBom)) | ConvertFrom-Json
            [int]$obj.BuildNumber | Should -BeGreaterThan 10000
            [string]::IsNullOrWhiteSpace([string]$obj.CpuVendor) | Should -BeFalse
            [string]::IsNullOrWhiteSpace([string]$obj.DeviceKind) | Should -BeFalse
            [double]$obj.TotalGB | Should -BeGreaterThan 0
            $obj.PreflightOk | Should -BeTrue
            [void]$results.Add($obj)
        }

        if ($results.Count -eq 2) {
            $results[0].BuildNumber | Should -Be $results[1].BuildNumber
            $results[0].CpuVendor | Should -Be $results[1].CpuVendor
            $results[0].DeviceKind | Should -Be $results[1].DeviceKind
            $results[0].TotalGB | Should -Be $results[1].TotalGB
        }
    }
    }

    Context 'Tier 4: Real-World Fresh-PC & OEM End-to-End Scenarios' -Tag 'Tier4' {

    It 'Scenario 1 (Fresh-PC Onboarding & Safe Preset Run): Win11 24H2 Home Laptop OEM profile -> Preflight -> Diff -> SmartOptimizer DryRun -> Backup -> HKCU Apply -> Scan-First Applied -> LIFO Undo -> NotApplied' -Tag 'E2E', 'Tier4', 'F5', 'F6', 'F7', 'F8' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'M2 must implement Get-KaanSystemProfile'
        (Get-Command -Name 'Get-KaanTweakCurrentState' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'M2/M3 must implement Get-KaanTweakCurrentState'

        $mockHomeLaptop = New-KaanSyntheticProfile-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Core' -EditionCategory 'Home' `
            -CpuVendor 'Intel' -CpuName 'Intel(R) Core(TM) Ultra 7 155H' -Cores 16 -LogicalProcessors 22 -IsIntelHybrid $true `
            -DeviceKind 'Laptop' -ChassisTypes @(10) -HasBattery $true -SupportsS0ModernStandby $true -SupportsS3Sleep $false -OemVendor 'LENOVO' -TotalGB 16.0 `
            -GPUs @(
                [PSCustomObject]@{
                    Name = 'NVIDIA GeForce RTX 4060 Laptop GPU'; Vendor = 'NVIDIA'; PciVendorId = '10DE'
                    DisplayClassKeyPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0001'
                    IsDiscrete = $true; IsPrimary = $true
                }
            )

        $sysProfile = Get-KaanSystemProfile -MockProfile $mockHomeLaptop -Refresh
        $sysProfile.OS.IsWin11 | Should -BeTrue
        $sysProfile.OS.Is24H2Plus | Should -BeTrue
        $sysProfile.OS.EditionCategory | Should -Be 'Home'
        $sysProfile.Chassis.DeviceKind | Should -Be 'Laptop'

        $preflight = Test-KaanPreflightCheck -BuildNumber 26100
        $preflight.Passed | Should -BeTrue

        $regRoot = New-KaanThrowawayRegRoot-E2E -Suffix 'Scen1'
        Set-ItemProperty -LiteralPath $regRoot -Name 'TelemetryTailored' -Value 1 -Type DWord -Force
        $safeOnboardingTweak = [PSCustomObject]@{
            Content    = 'E2E Fresh-PC Onboarding Preset Tweak'
            Risk       = 'safe'
            Reversible = $true
            registry   = @(
                [PSCustomObject]@{ Path = $regRoot; Name = 'TelemetryTailored'; Value = '0'; Type = 'DWord'; OriginalValue = '1' },
                [PSCustomObject]@{ Path = $regRoot; Name = 'StartTrackProgs'; Value = '0'; Type = 'DWord'; OriginalValue = '<RemoveEntry>' }
            )
        }
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2E_Scen1_SafeOnboarding' -Value $safeOnboardingTweak -Force

        # Diff Preview + SmartOptimizer -DryRun
        $diff = Get-KaanTweakDiffPreview -TweakKeys @('E2E_Scen1_SafeOnboarding') -BuildNumber 26100
        $diff.Summary.WillApply | Should -Be 1

        Mock Get-KaanCachedCimInstance {
            param($ClassName)
            switch ($ClassName) {
                'Win32_OperatingSystem' { return @([pscustomobject]@{ Caption = 'Microsoft Windows 11 Home' }) }
                'Win32_Processor' { return @([pscustomobject]@{ Name = 'Intel(R) Core(TM) Ultra 7 155H'; NumberOfCores = 16; NumberOfLogicalProcessors = 22 }) }
                'Win32_SystemEnclosure' { return @([pscustomobject]@{ ChassisTypes = @(10) }) }
                'Win32_VideoController' { return @([pscustomobject]@{ Name = 'NVIDIA GeForce RTX 4060 Laptop GPU'; PNPDeviceID = 'PCI\VEN_10DE&DEV_28E0\4&1&0&08' }) }
                default { return @() }
            }
        }
        Mock Get-CimInstance { @([pscustomobject]@{ EstimatedChargeRemaining = 88 }) }

        $opt = Invoke-KaanSmartOptimizer -DryRun
        $opt.IsLaptop | Should -BeTrue
        $opt.ApplySucceeded | Should -BeTrue
        # DryRun must not have mutated our throwaway key
        (Get-ItemProperty -LiteralPath $regRoot -Name 'TelemetryTailored').TelemetryTailored | Should -Be 1

        # Backup -> Apply -> Scan-First Applied -> LIFO Undo -> NotApplied
        $backupDir = Join-Path $TestDrive 'scen1_backups'
        $backup = Save-KaanTweakBackup -TweakKeys @('E2E_Scen1_SafeOnboarding') -BackupDir $backupDir
        $backup.Success | Should -BeTrue

        (Invoke-KaanTweak -TweakId 'E2E_Scen1_SafeOnboarding') | Should -BeTrue
        (Get-ItemProperty -LiteralPath $regRoot -Name 'TelemetryTailored').TelemetryTailored | Should -Be 0
        (Get-ItemProperty -LiteralPath $regRoot -Name 'StartTrackProgs').StartTrackProgs | Should -Be 0
        (Get-KaanTweakCurrentState -TweakEntry $safeOnboardingTweak) | Should -Be 'Applied'

        $restore = Restore-KaanTweakBackup -BackupPath $backup.Path
        $restore.Success | Should -BeTrue
        (Get-ItemProperty -LiteralPath $regRoot -Name 'TelemetryTailored').TelemetryTailored | Should -Be 1
        (Get-ItemProperty -LiteralPath $regRoot -Name 'StartTrackProgs' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Get-KaanTweakCurrentState -TweakEntry $safeOnboardingTweak) | Should -Be 'NotApplied'
    }

    It 'Scenario 2 (AMD Ryzen X3D Gaming Desktop Flow): Win11 24H2 Pro Dual-CCD X3D + NVIDIA dGPU preserves Balanced plan & XboxGamingOverlay, applies 24H2 MPO DisableOverlays=1, enforces >12GB RAM guard, and supports full LIFO undo' -Tag 'E2E', 'Tier4', 'F5', 'F6', 'F7' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'M2 must implement Get-KaanSystemProfile'

        $x3dProfile = New-KaanSyntheticProfile-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Professional' -EditionCategory 'Pro' `
            -CpuVendor 'AMD' -CpuName 'AMD Ryzen 9 7950X3D 16-Core Processor' -Cores 16 -LogicalProcessors 32 `
            -IsIntelHybrid $false -IsAmdX3d $true -IsAmdX3dDualCcd $true -HasAmd3dVCacheDriver $true `
            -DeviceKind 'Desktop' -ChassisTypes @(3) -HasBattery $false -SupportsS0ModernStandby $false -SupportsS3Sleep $true -OemVendor 'Micro-Star International Co., Ltd.' -TotalGB 32.0 `
            -GPUs @(
                [PSCustomObject]@{
                    Name                = 'NVIDIA GeForce RTX 4090'
                    Vendor              = 'NVIDIA'
                    PciVendorId         = '10DE'
                    PnpDeviceId         = 'PCI\VEN_10DE&DEV_2684&SUBSYS_51031462&REV_A1\4&2B3C4D5E&0&0008'
                    DisplayClassKeyPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0002'
                    DedicatedVramBytes  = 25769803776L
                    IsDiscrete          = $true
                    IsPrimary           = $true
                }
            )

        $sysProfile = Get-KaanSystemProfile -MockProfile $x3dProfile -Refresh
        $sysProfile.CPU.IsAmdX3dDualCcd | Should -BeTrue
        $sysProfile.CPU.HasAmd3dVCacheDriver | Should -BeTrue
        $sysProfile.Memory.TotalGB | Should -Be 32.0
        $sysProfile.GPUs[0].DisplayClassKeyPath | Should -Match '\\0002$'

        # 1. Xbox Game Bar allowlist preservation (critical for Dual-CCD X3D core parking)
        $allowlist = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.appx_allowlist
        @($allowlist.ProtectedPackages) | Should -Contain 'Microsoft.XboxGamingOverlay' -Because 'M2/M3 must add Microsoft.XboxGamingOverlay to appx_allowlist.json for AMD X3D'
        (Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.XboxGamingOverlay') | Should -BeTrue

        # 2. Dual-CCD X3D blocks blind Ultimate Performance; >12 GB RAM blocks SvcHostSplitThresholdInKB
        $ultPerfEntry = [PSCustomObject]@{ Content = 'Ultimate Performance'; ExcludedCpuTraits = @('AmdX3dDualCcd') }
        $ultCompat = Test-KaanTweakOsCompatibility -TweakEntry $ultPerfEntry -TweakKey 'WPFAddUltPerf' -SystemProfile $sysProfile
        $ultCompat.IsCompatible | Should -BeFalse
        $ultCompat.IsConditionBlocked | Should -BeTrue

        $svcHostEntry = [PSCustomObject]@{ Content = 'SvcHost Split'; MaxRamGB = 12 }
        $ramCompat = Test-KaanTweakOsCompatibility -TweakEntry $svcHostEntry -TweakKey 'SvcHost12GB' -SystemProfile $sysProfile
        $ramCompat.IsCompatible | Should -BeFalse
        $ramCompat.IsConditionBlocked | Should -BeTrue

        $servicesTweakJson = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks.WPFTweaksServices | ConvertTo-Json -Depth 6
        $servicesTweakJson | Should -Not -Match 'SvcHostSplitThresholdInKB' -Because 'M3 must remove SvcHostSplitThresholdInKB from WPFTweaksServices'
        $servicesTweakJson | Should -Not -Match 'SharedAccess' -Because 'M3 must remove SharedAccess from WPFTweaksServices'

        # 3. 24H2 MPO DisableOverlays=1 verification (mocking Set-KaanRegistry to avoid host HKLM mutation)
        $script:capturedMpoWrites = New-Object 'System.Collections.Generic.List[object]'
        Mock Set-KaanRegistry -ParameterFilter { $Path -like 'HKLM:*' } {
            param($Path, $Name, $Type, $Value, $Owner, $DryRun)
            $script:capturedMpoWrites.Add([pscustomobject]@{ Path = $Path; Name = $Name; Type = $Type; Value = $Value; Owner = $Owner; DryRun = [bool]$DryRun })
            return $true
        }
        (Set-KaanMpoState -DisableMpo) | Should -BeTrue
        $disableOverlaysWrite = @($script:capturedMpoWrites | Where-Object { $_.Name -eq 'DisableOverlays' -and [string]$_.Value -eq '1' })
        $disableOverlaysWrite.Count | Should -BeGreaterOrEqual 1 -Because 'M3 Set-KaanMpoState on Win11 24H2 (>=26100) must apply DisableOverlays=1'

        # 4. Full LIFO Undo over isolated throwaway HKCU mirror of X3D tweak state
        $regRoot = New-KaanThrowawayRegRoot-E2E -Suffix 'Scen2X3D'
        $x3dMirrorTweak = [PSCustomObject]@{
            Content    = 'E2E X3D MPO & Priority Mirror'
            Risk       = 'safe'
            Reversible = $true
            registry   = @(
                [PSCustomObject]@{ Path = $regRoot; Name = 'DisableOverlays'; Value = '1'; Type = 'DWord'; OriginalValue = '<RemoveEntry>' },
                [PSCustomObject]@{ Path = $regRoot; Name = 'Win32PrioritySeparation'; Value = '38'; Type = 'DWord'; OriginalValue = '2' }
            )
        }
        Set-ItemProperty -LiteralPath $regRoot -Name 'Win32PrioritySeparation' -Value 2 -Type DWord -Force
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2E_Scen2_X3D' -Value $x3dMirrorTweak -Force

        $backupDir = Join-Path $TestDrive 'scen2_backups'
        $bkp = Save-KaanTweakBackup -TweakKeys @('E2E_Scen2_X3D') -BackupDir $backupDir
        $bkp.Success | Should -BeTrue
        (Invoke-KaanTweak -TweakId 'E2E_Scen2_X3D') | Should -BeTrue
        (Get-ItemProperty -LiteralPath $regRoot -Name 'DisableOverlays').DisableOverlays | Should -Be 1
        (Restore-KaanTweakBackup -BackupPath $bkp.Path).Success | Should -BeTrue
        (Get-ItemProperty -LiteralPath $regRoot -Name 'DisableOverlays' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        (Get-ItemProperty -LiteralPath $regRoot -Name 'Win32PrioritySeparation').Win32PrioritySeparation | Should -Be 2
    }

    It 'Scenario 3 (Domain-Joined Enterprise/LTSC Workstation Flow): Win11 LTSC PartOfDomain=$true surfaces GPO warning, permits AllowTelemetry=0, enforces AppX allowlist protection, and runs non-admin DryRun with zero errors' -Tag 'E2E', 'Tier4', 'F5', 'F6', 'F7', 'F8' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'M2 must implement Get-KaanSystemProfile'

        $ltscProfile = New-KaanSyntheticProfile-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'EnterpriseS' -EditionCategory 'LTSC' `
            -PartOfDomain $true -CpuVendor 'Intel' -CpuName 'Intel(R) Xeon(R) W-2445' -Cores 10 -LogicalProcessors 20 -IsIntelHybrid $false `
            -DeviceKind 'Desktop' -ChassisTypes @(3) -HasBattery $false -SupportsS0ModernStandby $false -SupportsS3Sleep $true -OemVendor 'Dell Inc.' -TotalGB 64.0 `
            -GPUs @(
                [PSCustomObject]@{
                    Name                = 'Microsoft Basic Display Adapter'
                    Vendor              = 'Unknown'
                    PciVendorId         = ''
                    PnpDeviceId         = 'ROOT\BASICDISPLAY\0000'
                    DisplayClassKeyPath = $null
                    DedicatedVramBytes  = 0L
                    IsDiscrete          = $false
                    IsPrimary           = $true
                }
            )

        $sysProfile = Get-KaanSystemProfile -MockProfile $ltscProfile -Refresh
        $sysProfile.OS.EditionCategory | Should -Be 'LTSC'
        $sysProfile.OS.PartOfDomain | Should -BeTrue
        $sysProfile.GPUs[0].DisplayClassKeyPath | Should -BeNullOrEmpty

        # Domain GPO warning surfaced in preflight
        Mock Get-KaanCachedCimInstance {
            param($ClassName)
            if ($ClassName -eq 'Win32_ComputerSystem') {
                return @([pscustomobject]@{ PartOfDomain = $true; Domain = 'corp.example.local' })
            }
            return @()
        }
        $script:KaanSystemProfileCache = $null
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)['KaanSystemProfileCache'] = $null
        $preflight = Test-KaanPreflightCheck -BuildNumber 26100
        $preflight.HasWarnings | Should -BeTrue
        (@($preflight.Warnings) -join ' ') | Should -Match 'Domain|GPO|Etki Alan' -Because 'M2 must surface domain/GPO warning when PartOfDomain=$true'

        # Edition-gated AllowTelemetry=0: allowed on LTSC/Enterprise, blocked/flagged on Home
        $telemetryZeroEntry = [PSCustomObject]@{ Content = 'AllowTelemetry=0'; SupportedEditions = @('Enterprise', 'Education', 'LTSC') }
        $ltscTelemetryCompat = Test-KaanTweakOsCompatibility -TweakEntry $telemetryZeroEntry -TweakKey 'WPFTweaksTelemetry' -SystemProfile $sysProfile
        $ltscTelemetryCompat.IsCompatible | Should -BeTrue
        $ltscTelemetryCompat.IsConditionBlocked | Should -BeFalse

        $homeProfile = Get-KaanSystemProfile -MockProfile (New-KaanSyntheticProfile-E2E -BuildNumber 26100 -EditionId 'Core' -EditionCategory 'Home') -Refresh
        $homeTelemetryCompat = Test-KaanTweakOsCompatibility -TweakEntry $telemetryZeroEntry -TweakKey 'WPFTweaksTelemetry' -SystemProfile $homeProfile
        $homeTelemetryCompat.IsCompatible | Should -BeFalse
        $homeTelemetryCompat.IsConditionBlocked | Should -BeTrue

        # Fail-Open for Unknown/Virtual GPU DisplayClassKeyPath=$null on general tweaks
        $generalTweakCompat = Test-KaanTweakOsCompatibility -TweakEntry ([PSCustomObject]@{ Content = 'General Safe Tweak' }) -TweakKey 'E2E_General' -SystemProfile $sysProfile
        $generalTweakCompat.IsCompatible | Should -BeTrue
        $generalTweakCompat.IsConditionBlocked | Should -BeFalse

        # AppX allowlist protection enforced inside Invoke-KaanTweak
        $protectedAppxEntry = [PSCustomObject]@{ Content = 'Microsoft Store'; PackageId = 'Microsoft.WindowsStore'; Protected = $true }
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.appx | Add-Member -MemberType NoteProperty -Name 'WPFAppxProtectedStoreE2E' -Value $protectedAppxEntry -Force
        (Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.WindowsStore') | Should -BeTrue
        $appxInvokeResult = Invoke-KaanTweak -TweakId 'WPFAppxProtectedStoreE2E'
        $appxInvokeResult | Should -BeFalse -Because 'M2 must wire Test-KaanAppxProtected into Invoke-KaanTweak to block removing protected AppX packages'

        # Zero-error non-admin -DryRun pipeline
        $diff = Get-KaanTweakDiffPreview -TweakKeys @('WPFTweaksTelemetry') -BuildNumber 26100
        $diff.Summary.Total | Should -Be 1
        (Invoke-KaanTweak -TweakId 'WPFTweaksTelemetry' -DryRun) | Should -BeTrue
        $dryBkp = Save-KaanTweakBackup -TweakKeys @('WPFTweaksTelemetry') -BackupDir (Join-Path $TestDrive 'scen3_bkp') -DryRun
        $dryBkp.Success | Should -BeTrue
        $dryBkp.DryRun | Should -BeTrue
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).LoggedErrors.Count | Should -Be 0
    }

    It 'Scenario 4 (Fresh-PC Offline + Dry-Run Live WPF Launch Flow): Isolated compiled KaanUtil.ps1 launches in PS 5.1 (STA) and PS 7+ with -Offline -DryRun, verifies banners, Tweaks Ready, WPFTab1BT disabled, 0 UIUnhandledErrors, and clean ForceClose exit' -Tag 'E2E', 'Tier4', 'F2', 'F3', 'F4' {
        $engines = @($script:windowsPowerShell, $script:powerShellCore | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $engines.Count | Should -BeGreaterOrEqual 1

        $beforeHost = Get-KaanHostSnapshot-E2E -RepoRoot $script:repoRoot -HostLocalAppData $script:savedLocalAppData

        foreach ($eng in $engines) {
            $launch = Invoke-KaanSmokeLaunch-E2E -EnginePath $eng -CompiledPath $script:smokeBuild.CompiledPath -ScriptArguments @('-Offline', '-DryRun') -TimeoutSeconds 50
            $launch.TimedOut | Should -BeFalse -Because "Live WPF smoke launch timed out on '$eng'. Stdout: $($launch.Stdout) Stderr: $($launch.Stderr)"
            $launch.ExitCode | Should -Be 0 -Because "Live WPF exited $($launch.ExitCode) on '$eng'. Stderr: $($launch.Stderr)"
            $launch.Telemetry | Should -Not -BeNullOrEmpty
            $launch.Telemetry.Offline | Should -BeTrue
            $launch.Telemetry.DryRun | Should -BeTrue
            $launch.Telemetry.OfflineBannerVisibility | Should -Be 'Visible'
            $launch.Telemetry.DryRunBannerVisibility | Should -Be 'Visible'
            $launch.Telemetry.DryRunToggleChecked | Should -BeTrue
            $launch.Telemetry.CurrentTab | Should -Be 'Tweaks'
            $launch.Telemetry.TabReady | Should -BeTrue
            $launch.Telemetry.Tab1Enabled | Should -BeFalse
            [int]$launch.Telemetry.UIUnhandledErrors | Should -Be 0
            $launch.Telemetry.ForceCloseAtClose | Should -BeTrue
        }

        $afterHost = Get-KaanHostSnapshot-E2E -RepoRoot $script:repoRoot -HostLocalAppData $script:savedLocalAppData
        $afterHost.HostLogs | Should -Be $beforeHost.HostLogs
        $afterHost.RepoLogs | Should -Be $beforeHost.RepoLogs
        $afterHost.RepoRuntimeDirs | Should -Be $beforeHost.RepoRuntimeDirs
    }

    It 'Scenario 5 (Turkish Locale tr-TR Cross-Shell Pipeline): Isolated Compile, XAML/tr-TR locale parse, Tweak ID resolution, and throwaway HKCU Registry/Backup round-trip under forced tr-TR across PS 5.1 and PS 7+' -Tag 'E2E', 'Tier4', 'F2', 'F4', 'F7', 'F8' {
        $engines = @($script:windowsPowerShell, $script:powerShellCore | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $engines.Count | Should -BeGreaterOrEqual 1

        $trBuildRoot = (New-KaanSmokeBuildCopy-E2E -Name 'scen5-tr-build').BuildRoot
        $hashes = New-Object 'System.Collections.Generic.List[string]'

        foreach ($eng in $engines) {
            $regPath = New-KaanThrowawayRegRoot-E2E -Suffix 'Scen5Tr'
            Set-ItemProperty -LiteralPath $regPath -Name 'TurkishIKey' -Value 1 -Type DWord -Force
            $bkpDir = Join-Path $TestDrive ('scen5_bkp_' + [guid]::NewGuid().ToString('N'))

            $trOutPath = Join-Path $TestDrive ('scen5_out_' + [guid]::NewGuid().ToString('N') + '.json')
            $trPipelineScript = @'
$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')

$repo = $env:KAAN_E2E_REPO_ROOT
$buildCopy = $env:KAAN_E2E_BUILD_ROOT
$regPath = $env:KAAN_E2E_REG_PATH
$bkpDir = $env:KAAN_E2E_BKP_DIR

# 1. Compile under tr-TR
& $env:KAAN_E2E_SELF_EXE -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $buildCopy 'Compile.ps1') | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Compile.ps1 exited $LASTEXITCODE under tr-TR" }
$sha = [System.Security.Cryptography.SHA256]::Create()
try {
    $compiledHash = [BitConverter]::ToString($sha.ComputeHash([System.IO.File]::ReadAllBytes((Join-Path $buildCopy 'output\KaanUtil.ps1')))).Replace('-', '')
} finally {
    $sha.Dispose()
}

# 2. XAML & tr-TR.json parse
$xamlXml = [xml]([System.IO.File]::ReadAllText((Join-Path $repo 'xaml\inputXML.xaml'), [System.Text.Encoding]::UTF8))
$trJson = ([System.IO.File]::ReadAllText((Join-Path $repo 'config\locales\tr-TR.json'), [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
if ([string]::IsNullOrWhiteSpace([string]$trJson.tabs.Tweaks)) { throw 'Missing tr-TR tabs.Tweaks' }

# 3. Dot-source real helpers and run Resolve-KaanTweakId + Backup/Apply/Restore round-trip
foreach ($rel in @(
    'functions\private\Write-WinUtilLog.ps1',
    'functions\private\Write-KaanUiLog.ps1',
    'functions\private\Write-WinUtilErrorRecord.ps1',
    'functions\private\New-KaanResult.ps1',
    'functions\private\Test-KaanActionFailed.ps1',
    'functions\private\Test-KaanDryRunBlocked.ps1',
    'functions\private\Resolve-KaanRegistryTarget.ps1',
    'functions\private\New-KaanRegistryKeyIfMissing.ps1',
    'functions\private\Remove-KaanRegistryValueLiteral.ps1',
    'functions\private\Set-KaanRegistryGuard.ps1',
    'functions\private\Set-KaanRegistry.ps1',
    'functions\private\Set-WinUtilRegistry.ps1',
    'functions\private\Get-KaanLegacyKeyMap.ps1',
    'functions\private\Resolve-KaanTweakId.ps1',
    'functions\private\Save-KaanTweakBackup.ps1',
    'functions\private\Invoke-KaanTweakFunction.ps1',
    'functions\private\Invoke-KaanTweakScript.ps1',
    'functions\private\Set-KaanComboTweakState.ps1',
    'functions\private\Clear-KaanTempFiles.ps1',
    'functions\private\Test-KaanAppxProtected.ps1',
    'functions\public\Invoke-KaanTweak.ps1'
)) {
    . (Join-Path $repo $rel)
}

$cfg = @{}
foreach ($f in (Get-ChildItem -LiteralPath (Join-Path $repo 'config') -File -Filter '*.json')) {
    $raw = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
    if (-not [string]::IsNullOrWhiteSpace($raw)) { $cfg[$f.BaseName] = ($raw | ConvertFrom-Json) }
}
if ($cfg.ContainsKey('kaanconfig') -and -not $cfg.ContainsKey('crysisconfig')) { $cfg['crysisconfig'] = $cfg['kaanconfig'] }
if ($cfg.ContainsKey('kaantweaks') -and -not $cfg.ContainsKey('crysistweaks')) { $cfg['crysistweaks'] = $cfg['kaantweaks'] }
$global:sync = [System.Collections.Hashtable]::Synchronized(@{
    configs        = $cfg
    winutildir     = (Split-Path -Parent $bkpDir)
    logPath        = (Join-Path (Split-Path -Parent $bkpDir) 'tr-e2e.log')
    DryRun         = $false
    IsLocalCompile = $true
    LoggedErrors   = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
})

$resolved = @(Resolve-KaanTweakId -TweakId 'DISABLETELEMETRY')
$synthetic = [PSCustomObject]@{
    Content    = 'E2E TR Roundtrip'
    Risk       = 'safe'
    Reversible = $true
    registry   = @(
        [PSCustomObject]@{ Path = $regPath; Name = 'TurkishIKey'; Value = '0'; Type = 'DWord'; OriginalValue = '1' },
        [PSCustomObject]@{ Path = $regPath; Name = 'TurkishAbsent'; Value = 'İ'; Type = 'String'; OriginalValue = '<RemoveEntry>' }
    )
}
$global:sync.configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2E_TR_Roundtrip' -Value $synthetic -Force

$bkp = Save-KaanTweakBackup -TweakKeys @('E2E_TR_Roundtrip') -BackupDir $bkpDir
$applied = Invoke-KaanTweak -TweakId 'E2E_TR_Roundtrip'
$valDuring = (Get-ItemProperty -LiteralPath $regPath -Name 'TurkishIKey').TurkishIKey
$restored = Restore-KaanTweakBackup -BackupPath $bkp.Path
$valAfter = (Get-ItemProperty -LiteralPath $regPath -Name 'TurkishIKey').TurkishIKey
$absentAfter = Get-ItemProperty -LiteralPath $regPath -Name 'TurkishAbsent' -ErrorAction SilentlyContinue

$trPayload = [pscustomobject]@{
    CompiledHash = $compiledHash
    XamlLoaded   = ($null -ne $xamlXml.DocumentElement)
    ResolvedKey  = $resolved[0].Key
    BackupOk     = $bkp.Success
    RegExportOk  = ($null -ne $bkp.RegExportPath -and (Test-Path -LiteralPath $bkp.RegExportPath -PathType Leaf))
    AppliedOk    = $applied
    ValDuring    = $valDuring
    RestoreOk    = $restored.Success
    ValAfter     = $valAfter
    AbsentGone   = ($null -eq $absentAfter)
} | ConvertTo-Json -Compress
[System.IO.File]::WriteAllText($env:KAAN_E2E_TR_OUT, $trPayload, (New-Object System.Text.UTF8Encoding($false)))
'@
            $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($trPipelineScript))
            $envMap = @{
                KAAN_E2E_REPO_ROOT  = $script:repoRoot
                KAAN_E2E_BUILD_ROOT = $trBuildRoot
                KAAN_E2E_REG_PATH   = $regPath
                KAAN_E2E_BKP_DIR    = $bkpDir
                KAAN_E2E_SELF_EXE   = $eng
                KAAN_E2E_TR_OUT     = $trOutPath
                LOCALAPPDATA        = $script:runLocalAppData
            }
            $res = Invoke-KaanProcess-E2E -FileName $eng -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" -Environment $envMap -TimeoutMs 60000
            $res.ExitCode | Should -Be 0 -Because "tr-TR pipeline failed on $eng`: $($res.Combined)"
            Test-Path -LiteralPath $trOutPath -PathType Leaf | Should -BeTrue
            $outObj = ([System.IO.File]::ReadAllText($trOutPath, $script:utf8NoBom)) | ConvertFrom-Json
            $outObj.XamlLoaded | Should -BeTrue
            $outObj.ResolvedKey | Should -Be 'WPFTweaksTelemetry'
            $outObj.BackupOk | Should -BeTrue
            $outObj.RegExportOk | Should -BeTrue
            $outObj.AppliedOk | Should -BeTrue
            [int]$outObj.ValDuring | Should -Be 0
            $outObj.RestoreOk | Should -BeTrue
            [int]$outObj.ValAfter | Should -Be 1
            $outObj.AbsentGone | Should -BeTrue
            [void]$hashes.Add([string]$outObj.CompiledHash)
        }

        if ($hashes.Count -eq 2) {
            $hashes[0] | Should -Be $hashes[1] -Because 'Compile.ps1 under tr-TR must produce byte-identical output across PS 5.1 and PS 7+'
        }
    }

    It 'Scenario 6 (Clean Distribution & Repo Readiness Check): Zero AI/personal residue, deterministic TestDrive Compile.ps1 build, Test-KaanIntegrity.ps1 = 0 issues, PSScriptAnalyzer = 0 Error/ParseError, and E2E suite BOM/CRLF/dual-shell AST valid' -Tag 'E2E', 'Tier4', 'F1', 'F2' {
        # 1. Prohibited residue absence
        $prohibited = @(
            '.agents', 'graft', 'testResults.xml', 'tools\Logs', 'tools\Reports', 'tools\State',
            '.github\context-mode', 'AGENTS.md', 'SPEC.md', 'CLAUDE.md', 'functions\public\Invoke-KaanCrysisEngineTweak.ps1'
        )
        $presentProhibited = @($prohibited | Where-Object { Test-Path -LiteralPath (Join-Path $script:repoRoot $_) })
        $presentProhibited | Should -BeNullOrEmpty

        $dnsNeedle = ('23ea' + 'ec') + '|45\.90\.28\.234|Anti' + 'gravity'
        $scanFiles = New-Object 'System.Collections.Generic.List[System.IO.FileInfo]'
        foreach ($dir in @('scripts', 'functions', 'config', 'xaml')) {
            $fullDir = Join-Path $script:repoRoot $dir
            if (Test-Path -LiteralPath $fullDir -PathType Container) {
                foreach ($f in (Get-ChildItem -LiteralPath $fullDir -Recurse -File)) {
                    if ($f.Extension.ToLowerInvariant() -in @('.ps1', '.json', '.xaml')) {
                        [void]$scanFiles.Add($f)
                    }
                }
            }
        }
        $residueHits = @(foreach ($sf in $scanFiles) {
            $txt = [System.IO.File]::ReadAllText($sf.FullName, $script:utf8NoBom)
            if ([regex]::IsMatch($txt, $dnsNeedle, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                $sf.FullName
            }
        })
        $residueHits | Should -BeNullOrEmpty

        # 2. Isolated deterministic Compile.ps1 rebuild
        $distBuild = New-KaanSmokeBuildCopy-E2E -Name 'scen6-dist-build'
        $distFmt = Test-KaanUtf8BomAndCrlf-E2E -Path $distBuild.CompiledPath
        $distFmt.HasBom | Should -BeTrue
        $distFmt.HasCrlf | Should -BeTrue
        $distFmt.HasLoneLf | Should -BeFalse

        # 3. Test-KaanIntegrity.ps1 (0 issues)
        $integrityProc = Invoke-KaanProcess-E2E -FileName $script:primaryEngine -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + (Join-Path $script:repoRoot 'Test-KaanIntegrity.ps1') + '"') -TimeoutMs 60000
        $integrityProc.ExitCode | Should -Be 0 -Because "Test-KaanIntegrity.ps1 failed:`n$($integrityProc.Combined)"

        # 4. PSScriptAnalyzer (0 Error/ParseError across entrypoints, runtime sources, tools, and all pester\e2e tests in an isolated child process)
        $pssaTempDir = Join-Path $TestDrive 'scen6-pssa-temp'
        if (-not (Test-Path -LiteralPath $pssaTempDir -PathType Container)) {
            New-Item -ItemType Directory -Path $pssaTempDir -Force | Out-Null
        }
        $pssaOutPath = Join-Path $TestDrive 'scen6-pssa-result.json'
        if (Test-Path -LiteralPath $pssaOutPath -PathType Leaf) {
            Remove-Item -LiteralPath $pssaOutPath -Force
        }
        $pssaChildScript = @'
$ErrorActionPreference = 'Stop'
Import-Module PSScriptAnalyzer -ErrorAction Stop
$repoRoot = $env:KAAN_E2E_REPO_ROOT
$settingsPath = Join-Path $repoRoot 'lint\PSScriptAnalyser.ps1'
if (-not (Test-Path -LiteralPath $settingsPath -PathType Leaf)) {
    throw "Missing PSScriptAnalyzer settings file: $settingsPath"
}
$lintTargets = @(
    'Start-KaanUtil.ps1',
    'Compile.ps1',
    'Test-KaanIntegrity.ps1',
    'run.ps1',
    'scripts',
    'functions',
    'tools',
    'lint',
    'assets\KaanProfile.ps1',
    'pester\e2e'
)
$pssaErrors = @()
$checkedTargets = 0
$e2eFileCount = @(Get-ChildItem -LiteralPath (Join-Path $repoRoot 'pester\e2e') -Recurse -File -Filter '*.Tests.ps1').Count
$blocking = New-Object 'System.Collections.Generic.List[object]'
foreach ($lt in $lintTargets) {
    $ltPath = Join-Path $repoRoot $lt
    if (Test-Path -LiteralPath $ltPath) {
        $checkedTargets++
        $results = @(Invoke-ScriptAnalyzer -Path $ltPath -Settings $settingsPath -Severity @('Error', 'ParseError') -Recurse -ErrorVariable +pssaErrors)
        foreach ($diag in $results) {
            if ([string]$diag.Severity -in @('Error', 'ParseError')) {
                [void]$blocking.Add([pscustomobject]@{
                    ScriptName = [string]$diag.ScriptName
                    Line       = [int]$diag.Line
                    RuleName   = [string]$diag.RuleName
                    Severity   = [string]$diag.Severity
                    Message    = [string]$diag.Message
                })
            }
        }
    }
}
if ($pssaErrors.Count -gt 0) {
    throw ("PSScriptAnalyzer emitted errors: " + (($pssaErrors | ForEach-Object { $_.ToString() }) -join '; '))
}
$payload = [pscustomobject]@{
    CheckedTargets = $checkedTargets
    E2eFileCount   = $e2eFileCount
    BlockingCount  = $blocking.Count
    Blocking       = @($blocking.ToArray())
} | ConvertTo-Json -Depth 10 -Compress
[System.IO.File]::WriteAllText($env:KAAN_E2E_PSSA_OUT, $payload, (New-Object System.Text.UTF8Encoding($false)))
exit 0
'@
        $pssaEncoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($pssaChildScript))
        $pssaEnv = @{
            KAAN_E2E_REPO_ROOT = $script:repoRoot
            KAAN_E2E_PSSA_OUT  = $pssaOutPath
            TEMP               = $pssaTempDir
            TMP                = $pssaTempDir
        }
        $pssaProc = Invoke-KaanProcess-E2E -FileName $script:primaryEngine -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $pssaEncoded" -Environment $pssaEnv -TimeoutMs 120000
        $pssaProc.ExitCode | Should -Be 0 -Because "Isolated PSScriptAnalyzer child process failed:`n$($pssaProc.Combined)"
        Test-Path -LiteralPath $pssaOutPath -PathType Leaf | Should -BeTrue
        $pssaSummary = ([System.IO.File]::ReadAllText($pssaOutPath, $script:utf8NoBom)) | ConvertFrom-Json
        [int]$pssaSummary.CheckedTargets | Should -BeGreaterOrEqual 10
        [int]$pssaSummary.E2eFileCount | Should -BeGreaterOrEqual 6
        $blockingLint = if ($null -eq $pssaSummary.Blocking) { @() } else { @($pssaSummary.Blocking) }
        [int]$pssaSummary.BlockingCount | Should -Be 0 -Because (($blockingLint | ForEach-Object { "$($_.ScriptName):$($_.Line) [$($_.Severity)] $($_.RuleName): $($_.Message)" }) -join '; ')
        $blockingLint.Count | Should -Be 0 -Because (($blockingLint | ForEach-Object { "$($_.ScriptName):$($_.Line) [$($_.Severity)] $($_.RuleName): $($_.Message)" }) -join '; ')

        # 5. All pester/e2e/*.Tests.ps1 have UTF-8 BOM + CRLF and 0 AST parse errors in PS 5.1 and PS 7+
        $e2eFiles = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'pester\e2e') -File -Filter '*.Tests.ps1')
        $e2eFiles.Count | Should -BeGreaterOrEqual 1
        foreach ($ef in $e2eFiles) {
            $eFmt = Test-KaanUtf8BomAndCrlf-E2E -Path $ef.FullName
            $eFmt.HasBom | Should -BeTrue -Because "$($ef.Name) must have UTF-8 BOM"
            $eFmt.HasCrlf | Should -BeTrue -Because "$($ef.Name) must use CRLF"
            $eFmt.HasLoneLf | Should -BeFalse -Because "$($ef.Name) must not have lone LF"
            if ($script:windowsPowerShell) {
                $a5 = Get-KaanAstErrorCount-E2E -EnginePath $script:windowsPowerShell -TargetPath $ef.FullName
                $a5.Count | Should -Be 0 -Because "$($ef.Name) PS 5.1 AST errors: $($a5.Messages -join '; ')"
            }
            if ($script:powerShellCore) {
                $a7 = Get-KaanAstErrorCount-E2E -EnginePath $script:powerShellCore -TargetPath $ef.FullName
                $a7.Count | Should -Be 0 -Because "$($ef.Name) PS 7+ AST errors: $($a7.Messages -join '; ')"
            }
        }
    }
    }
}

AfterAll {
    if (-not [string]::IsNullOrWhiteSpace($script:smokeIoRoot) -and (Test-Path -LiteralPath $script:smokeIoRoot -PathType Container)) {
        Remove-Item -LiteralPath $script:smokeIoRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
