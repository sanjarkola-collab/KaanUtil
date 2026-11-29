#===========================================================================
# Tests - General Sanity
#===========================================================================

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    function script:Test-WinUtilParser {
        param([string]$Path)

        $tokens = $null
        $syntaxErrors = $null
        [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$syntaxErrors) | Out-Null

        if ($syntaxErrors.Count -ne 0) {
            throw ($syntaxErrors | Out-String)
        }
    }

    function script:Invoke-WindowsPowerShellParser {
        param([string[]]$Path)

        $windowsPowerShell = Get-Command powershell.exe -ErrorAction SilentlyContinue
        if (-not $windowsPowerShell) {
            Set-ItResult -Skipped -Because "powershell.exe is not available on this platform."
            return
        }

        # The list goes through a file: an environment variable caps at 32767 characters, which a
        # few hundred absolute paths under a deep checkout (a worktree, for instance) exceed
        $previousPaths = $env:WINUTIL_TEST_PARSE_PATHS
        $pathListFile = [IO.Path]::GetTempFileName()
        try {
            [IO.File]::WriteAllLines($pathListFile, [string[]]@($Path), [Text.UTF8Encoding]::new($false))
            $env:WINUTIL_TEST_PARSE_PATHS = $pathListFile
            $parseScript = @'
$ErrorActionPreference = 'Stop'
$paths = [IO.File]::ReadAllLines($env:WINUTIL_TEST_PARSE_PATHS, [Text.Encoding]::UTF8) | Where-Object { $_ }
$failed = @()

foreach ($path in $paths) {
    $tokens = $null
    $syntaxErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$syntaxErrors) | Out-Null

    if ($syntaxErrors.Count -ne 0) {
        $messages = $syntaxErrors | ForEach-Object { $_.Message }
        $failed += "[$path] $($messages -join '; ')"
    }
}

if ($failed.Count -gt 0) {
    $failed -join [Environment]::NewLine
    exit 1
}
'@

            $encodedCommand = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($parseScript))
            $output = & $windowsPowerShell.Source -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encodedCommand 2>&1
            if ($LASTEXITCODE -ne 0) {
                throw "Windows PowerShell parser failed:`n$($output | Out-String)"
            }
        } finally {
            Remove-Item -LiteralPath $pathListFile -Force -ErrorAction SilentlyContinue
            if ($null -eq $previousPaths) {
                Remove-Item Env:\WINUTIL_TEST_PARSE_PATHS -ErrorAction SilentlyContinue
            } else {
                $env:WINUTIL_TEST_PARSE_PATHS = $previousPaths
            }
        }
    }
}

Describe "PowerShell source sanity" {
    $scriptCases = @(
        "Compile.ps1",
        "Start-KaanUtil.ps1",
        "run.ps1",
        "Test-KaanIntegrity.ps1",
        "scripts\start.ps1",
        "scripts\main.ps1"
    ) | ForEach-Object {
        @{
            Name = $_
            Path = Join-Path $repoRoot $_
        }
    }

    foreach ($scriptCase in $scriptCases) {
        It "parses $($scriptCase.Name) with the current PowerShell parser" -TestCases $scriptCase {
            param([string]$Path)

            Test-WinUtilParser -Path $Path
        }
    }

    It "parses WinUtil source files with Windows PowerShell when available" {
        $sourcePaths = @(
            Join-Path $script:repoRoot "Compile.ps1"
            Join-Path $script:repoRoot "Start-KaanUtil.ps1"
            Join-Path $script:repoRoot "run.ps1"
            Join-Path $script:repoRoot "Test-KaanIntegrity.ps1"
            Join-Path $script:repoRoot "scripts\start.ps1"
            Join-Path $script:repoRoot "scripts\main.ps1"
            Get-ChildItem -Path (Join-Path $script:repoRoot "functions") -Filter *.ps1 -Recurse | Select-Object -ExpandProperty FullName
        )

        Invoke-WindowsPowerShellParser -Path $sourcePaths
    }
}

Describe "Compiled KaanUtil sanity" {
    BeforeAll {
        # Compiled from a copy: a test run must not rewrite the working tree's output folder
        $script:buildRoot = Join-Path $TestDrive "sanity-build"
        New-Item -ItemType Directory -Path $script:buildRoot -Force | Out-Null
        foreach ($folder in @("scripts", "functions", "config", "xaml")) {
            Copy-Item -LiteralPath (Join-Path $script:repoRoot $folder) -Destination $script:buildRoot -Recurse -Force
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot "Compile.ps1") -Destination $script:buildRoot -Force
        foreach ($optionalInput in @("tools\autounattend.xml", "tools\DriverManager.ps1", "assets\KaanProfile.ps1", "assets\offline\manifest.json")) {
            $optionalSource = Join-Path $script:repoRoot $optionalInput
            if (Test-Path -LiteralPath $optionalSource -PathType Leaf) {
                $optionalTarget = Join-Path $script:buildRoot $optionalInput
                New-Item -ItemType Directory -Path (Split-Path -Parent $optionalTarget) -Force | Out-Null
                Copy-Item -LiteralPath $optionalSource -Destination $optionalTarget -Force
            }
        }

        $script:compiledPath = Join-Path $script:buildRoot "output\KaanUtil.ps1"
        & (Join-Path $script:buildRoot "Compile.ps1") | Out-Null
        $script:compileExitCode = $LASTEXITCODE
    }

    It "generates output\KaanUtil.ps1 and nothing else" {
        $script:compileExitCode | Should -Be 0
        Test-Path -Path $script:compiledPath | Should -BeTrue
        Test-Path -Path (Join-Path $script:buildRoot "winutil.ps1") | Should -BeFalse
        Test-Path -Path (Join-Path $script:buildRoot "output\winutil.ps1") | Should -BeFalse
    }

    It "writes the compiled script as UTF-8 with BOM" {
        $bytes = [IO.File]::ReadAllBytes($script:compiledPath)
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeTrue
    }

    It "parses compiled KaanUtil.ps1 with the current PowerShell parser" {
        Test-WinUtilParser -Path $script:compiledPath
    }

    It "parses compiled KaanUtil.ps1 with Windows PowerShell when available" {
        Invoke-WindowsPowerShellParser -Path $script:compiledPath
    }

    It "contains embedded configs, XAML, autounattend XML, and runspace bootstrap" {
        $content = Get-Content -Path $script:compiledPath -Raw
        $requiredSnippets = @(
            ('$sync.configs.applications = @' + "'"),
            ('$inputXML = @' + "'"),
            ('$WinUtilAutounattendXml = @' + "'"),
            '$sync.KaanEmbeddedScripts = @{}',
            "SessionStateVariableEntry",
            "SessionStateFunctionEntry",
            "[runspacefactory]::CreateRunspacePool",
            "[runspacefactory]::CreateRunspace(`$Host, (New-WinUtilSessionState))",
            "function Invoke-WPFRunspace",
            "function Start-WinUtilJob",
            "function Get-KaanAssetPath",
            "function Resolve-KaanBundledScript"
        )
        if (Test-Path -LiteralPath (Join-Path $script:repoRoot "assets\offline\manifest.json")) {
            $requiredSnippets += ('$sync.KaanOfflineManifest = @' + "'")
        }
        if (Test-Path -LiteralPath (Join-Path $script:repoRoot "config\locales")) {
            $requiredSnippets += '$sync.configs.locales = New-Object -TypeName psobject'
        }
        foreach ($bundle in @(@("tools\DriverManager.ps1", "DriverManager.ps1"), @("assets\KaanProfile.ps1", "KaanProfile.ps1"))) {
            if (Test-Path -LiteralPath (Join-Path $script:repoRoot $bundle[0])) {
                $requiredSnippets += ('$sync.KaanEmbeddedScripts[''' + $bundle[1] + '''] = ''')
            }
        }

        foreach ($snippet in $requiredSnippets) {
            if (-not $content.Contains($snippet)) {
                throw "Compiled script is missing expected content: $snippet"
            }
        }
    }

    It "embeds every config JSON exactly as written" {
        $content = [IO.File]::ReadAllText($script:compiledPath)
        foreach ($configFile in @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "config") -Filter *.json -File)) {
            $configMatch = [regex]::Match(
                $content,
                "(?s)\`$sync\.configs\.$([regex]::Escape($configFile.BaseName)) = @'\r\n(?<json>.*?)\r\n'@ \| ConvertFrom-Json"
            )
            if (-not $configMatch.Success) {
                throw "Compiled script is missing embedded config: $($configFile.Name)"
            }
            $sourceText = [IO.File]::ReadAllText($configFile.FullName, (New-Object System.Text.UTF8Encoding($false)))
            $configMatch.Groups["json"].Value | Should -BeExactly $sourceText -Because "$($configFile.Name) must not be reserialized"
        }
    }

    It "preserves compile source ordering" {
        $content = Get-Content -Path $script:compiledPath -Raw
        $orderedSnippets = @(
            '# KaanCompileInputs: ',
            '$sync.version =',
            'function Add-SelectedAppsMenuItem',
            ('$sync.configs.applications = @' + "'"),
            ('$inputXML = @' + "'"),
            ('$WinUtilAutounattendXml = @' + "'"),
            '#region KaanAppCatalog',
            '$uiShell = [powershell]::Create()'
        )

        $lastIndex = -1
        foreach ($snippet in $orderedSnippets) {
            $index = $content.IndexOf($snippet)
            if ($index -lt 0) {
                throw "Compiled script is missing expected ordered content: $snippet"
            }
            if ($index -le $lastIndex) {
                throw "Compiled script content is out of order near: $snippet"
            }

            $lastIndex = $index
        }
    }

    It "replaces the generated build date placeholder" {
        $content = Get-Content -Path $script:compiledPath -Raw
        $expectedBuildDate = [DateTime]::Now.ToString("yy.MM.dd", [Globalization.CultureInfo]::InvariantCulture)
        $expectedLocalCompile = (-not [string]::Equals($env:GITHUB_ACTIONS, "true", [StringComparison]::OrdinalIgnoreCase)).ToString().ToLowerInvariant()

        $content | Should -Not -Match ([regex]::Escape("#{replaceme}"))
        $content | Should -Not -Match ([regex]::Escape("#{islocalcompile}"))
        $content | Should -Match ([regex]::Escape('$sync.version = "' + $expectedBuildDate + '"'))
        $content | Should -Match ([regex]::Escape('$sync.IsLocalCompile = "' + $expectedLocalCompile + '" -eq "true"'))
    }

    It "brands the console banner and window title as KaanUtil, not WinUtil or Chris Titus Tech" {
        foreach ($entryScript in @("scripts\start.ps1", "scripts\main.ps1")) {
            $entryText = Get-Content -Path (Join-Path $script:repoRoot $entryScript) -Raw
            $entryText | Should -Not -Match 'Chris Titus Tech' -Because "$entryScript prints the startup banner"
            $entryText | Should -Not -Match 'WindowTitle = "WinUtil"' -Because "$entryScript sets the console title"
        }
        (Get-Content -Path $script:compiledPath -Raw) | Should -Match 'WindowTitle = if \(\$sync\.DryRun\) \{ "KaanUtil Pro \[DryRun\]" \} else \{ "KaanUtil Pro" \}'
    }
}

Describe "Runspace sanity" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Get-WinUtilRunspacePoolLock.ps1")
        . (Join-Path $script:repoRoot "functions\private\Register-WinUtilRunspaceCleanup.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-WPFRunspace.ps1")
        . (Join-Path $script:repoRoot "functions\private\Close-WinUtilRunspacePool.ps1")
        . (Join-Path $script:repoRoot "functions\private\Stop-WinUtilActiveWork.ps1")
        . (Join-Path $script:repoRoot "functions\private\New-WinUtilSessionState.ps1")
        . (Join-Path $script:repoRoot "functions\private\Initialize-WinUtilRunspacePool.ps1")
    }

    It "returns a single async handle and runs a scriptblock with arguments in the shared runspace pool" {
        $script:sync = [Hashtable]::Synchronized(@{ SmokeValue = "shared" })
        $initialSessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        $syncVariable = New-Object System.Management.Automation.Runspaces.SessionStateVariableEntry -ArgumentList "sync", $script:sync, $null
        $initialSessionState.Variables.Add($syncVariable)
        $script:sync.runspace = [runspacefactory]::CreateRunspacePool(1, 2, $initialSessionState, $Host)
        $script:sync.runspace.Open()

        try {
            $script:sync.Result = $null
            $handle = Invoke-WPFRunspace -ArgumentList "argument" -ParameterList @(,("NamedValue", "parameter")) -ScriptBlock {
                param($ArgumentValue, [string]$NamedValue)

                Start-Sleep -Milliseconds 200
                $sync.Result = "$ArgumentValue|$NamedValue|$($sync.SmokeValue)"
            }

            ($handle -is [System.IAsyncResult]) | Should -BeTrue
            ($handle -is [array]) | Should -BeFalse
            $handle.AsyncWaitHandle.WaitOne(5000) | Should -BeTrue
            $script:sync.Result | Should -Be "argument|parameter|shared"
        } finally {
            if ($script:sync -and $script:sync.runspace) {
                $script:sync.runspace.Close()
                $script:sync.runspace.Dispose()
            }

            Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        }
    }
}
