#===========================================================================
# Tests - KaanUtil build and launch contract
#
# Compiles copies of the repository (never the working tree) and checks what
# Compile.ps1, scripts/start.ps1 and scripts/main.ps1 promise: one output file,
# identical bytes from Windows PowerShell 5.1 and PowerShell 7, one catalog key
# per app, the documented switches, and exit code 4 for arguments that are wrong.
# Start-KaanUtil.ps1 runs in temporary trees with a stand-in compiler: its exit
# codes survive any caller, and it rebuilds only for files Compile.ps1 reads.
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:windowsPowerShell = (Get-Command powershell.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $script:powerShellCore = (Get-Command pwsh.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $script:documentedParameters = @("Config", "Preset", "Offline", "DryRun", "Action", "Terminal", "TUI", "Gui", "ApplyAll", "Undo", "OnlyApps", "Unattended")

    function script:New-KaanBuildCopy {
        param([Parameter(Mandatory)][string]$Name)

        $copyRoot = Join-Path $TestDrive $Name
        New-Item -ItemType Directory -Path $copyRoot -Force | Out-Null
        foreach ($folder in @("scripts", "functions", "config", "xaml")) {
            Copy-Item -LiteralPath (Join-Path $script:repoRoot $folder) -Destination $copyRoot -Recurse -Force
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot "Compile.ps1") -Destination $copyRoot -Force
        foreach ($optionalInput in @("tools\autounattend.xml", "tools\DriverManager.ps1", "assets\KaanProfile.ps1", "assets\offline\manifest.json")) {
            $optionalSource = Join-Path $script:repoRoot $optionalInput
            if (Test-Path -LiteralPath $optionalSource -PathType Leaf) {
                $optionalTarget = Join-Path $copyRoot $optionalInput
                New-Item -ItemType Directory -Path (Split-Path -Parent $optionalTarget) -Force | Out-Null
                Copy-Item -LiteralPath $optionalSource -Destination $optionalTarget -Force
            }
        }
        return $copyRoot
    }

    # Runs Compile.ps1 in its own process from an unrelated folder, which is how an elevated
    # prompt (C:\Windows\System32) or another script would start it
    function script:Invoke-KaanCompile {
        param(
            [Parameter(Mandatory)][string]$Engine,
            [Parameter(Mandatory)][string]$CopyRoot
        )

        Push-Location $env:SystemRoot
        try {
            $compileOutput = & $Engine -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $CopyRoot "Compile.ps1") 2>&1
            return [pscustomobject]@{
                ExitCode = $LASTEXITCODE
                Output   = ($compileOutput | Out-String)
            }
        } finally {
            Pop-Location
        }
    }

    function script:Get-KaanFileHash {
        param([Parameter(Mandatory)][string]$Path)
        return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    }

    $script:buildRoot = New-KaanBuildCopy -Name "build"
    $script:compiledPath = Join-Path $script:buildRoot "output\KaanUtil.ps1"
    $script:primaryEngine = if ($script:windowsPowerShell) { $script:windowsPowerShell } else { $script:powerShellCore }
    $script:primaryCompile = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $script:buildRoot
    $script:primaryHash = if (Test-Path -LiteralPath $script:compiledPath) { Get-KaanFileHash -Path $script:compiledPath } else { $null }
}

Describe "Compile.ps1" {
    It "builds output\KaanUtil.ps1 from any working directory and nothing else" {
        $script:primaryCompile.ExitCode | Should -Be 0 -Because $script:primaryCompile.Output
        Test-Path -LiteralPath $script:compiledPath -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $script:buildRoot "winutil.ps1") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:buildRoot "output\winutil.ps1") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $env:SystemRoot "output\KaanUtil.ps1") | Should -BeFalse
    }

    It "stamps the input inventory that Start-KaanUtil.ps1 compares" {
        $firstLine = [IO.File]::ReadAllLines($script:compiledPath)[0]
        $stamp = [regex]::Match($firstLine, '^# KaanCompileInputs: functions=(\d+);config=(\d+);locales=(\d+)$')
        $stamp.Success | Should -BeTrue

        $functionCount = @(Get-ChildItem -LiteralPath (Join-Path $script:buildRoot "functions") -Recurse -File -Filter *.ps1 | Where-Object { $_.Extension -eq ".ps1" }).Count
        $configCount = @(Get-ChildItem -LiteralPath (Join-Path $script:buildRoot "config") -File -Filter *.json).Count
        $localeCount = @(Get-ChildItem -LiteralPath (Join-Path $script:buildRoot "config\locales") -File -Filter *.json -ErrorAction SilentlyContinue).Count
        [int]$stamp.Groups[1].Value | Should -Be $functionCount
        [int]$stamp.Groups[2].Value | Should -Be $configCount
        [int]$stamp.Groups[3].Value | Should -Be $localeCount
    }

    It "produces byte-identical output under Windows PowerShell 5.1 and PowerShell 7" {
        if (-not $script:windowsPowerShell -or -not $script:powerShellCore) {
            Set-ItResult -Skipped -Because "both powershell.exe and pwsh.exe are needed"
            return
        }

        $coreCompile = Invoke-KaanCompile -Engine $script:powerShellCore -CopyRoot $script:buildRoot
        $coreCompile.ExitCode | Should -Be 0 -Because $coreCompile.Output
        Get-KaanFileHash -Path $script:compiledPath | Should -Be $script:primaryHash
    }

    It "fails with exit code 1 and writes nothing when a required input is missing" {
        $brokenRoot = New-KaanBuildCopy -Name "missing-xaml"
        Remove-Item -LiteralPath (Join-Path $brokenRoot "xaml\inputXML.xaml")

        $result = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $brokenRoot

        $result.ExitCode | Should -Be 1
        Test-Path -LiteralPath (Join-Path $brokenRoot "output\KaanUtil.ps1") | Should -BeFalse
    }

    It "keeps the previous build when a config file is empty" {
        $brokenRoot = New-KaanBuildCopy -Name "empty-config"
        $firstBuild = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $brokenRoot
        $firstBuild.ExitCode | Should -Be 0 -Because $firstBuild.Output
        $previousHash = Get-KaanFileHash -Path (Join-Path $brokenRoot "output\KaanUtil.ps1")
        [IO.File]::WriteAllText((Join-Path $brokenRoot "config\themes.json"), "")

        $result = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $brokenRoot

        $result.ExitCode | Should -Be 1
        Get-KaanFileHash -Path (Join-Path $brokenRoot "output\KaanUtil.ps1") | Should -Be $previousHash
    }

    It "removes its temporary file and keeps the previous build when the target cannot be replaced" {
        $lockedRoot = New-KaanBuildCopy -Name "locked-target"
        $firstBuild = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $lockedRoot
        $firstBuild.ExitCode | Should -Be 0 -Because $firstBuild.Output
        $target = Join-Path $lockedRoot "output\KaanUtil.ps1"
        $previousHash = Get-KaanFileHash -Path $target

        (Get-Item -LiteralPath $target).IsReadOnly = $true
        try {
            $result = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $lockedRoot
        } finally {
            (Get-Item -LiteralPath $target).IsReadOnly = $false
        }

        $result.ExitCode | Should -Be 1
        Test-Path -LiteralPath ($target + ".tmp") | Should -BeFalse
        Get-KaanFileHash -Path $target | Should -Be $previousHash
    }

    It "swaps the finished build in as one step, so a reader that has the old one open never sees a mix" {
        # Copy(overwrite) rewrote the target in place: a half-written file survived an
        # interruption, and a reader holding the old build saw it change under its feet. Replace
        # leaves the old file intact for whoever has it open.
        $swapRoot = New-KaanBuildCopy -Name "atomic-swap"
        $firstBuild = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $swapRoot
        $firstBuild.ExitCode | Should -Be 0 -Because $firstBuild.Output
        $target = Join-Path $swapRoot "output\KaanUtil.ps1"
        $previousHash = Get-KaanFileHash -Path $target
        [IO.File]::AppendAllText((Join-Path $swapRoot "functions\private\Get-KaanSwapProbe.ps1"), "function Get-KaanSwapProbe { 1 }`r`n")

        $reader = [IO.File]::Open($target, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try {
            $secondBuild = Invoke-KaanCompile -Engine $script:primaryEngine -CopyRoot $swapRoot
            $secondBuild.ExitCode | Should -Be 0 -Because $secondBuild.Output

            $reader.Position = 0
            $oldBytes = New-Object System.IO.MemoryStream
            $reader.CopyTo($oldBytes)
            $hasher = [System.Security.Cryptography.SHA256]::Create()
            try { $seenByReader = [BitConverter]::ToString($hasher.ComputeHash($oldBytes.ToArray())).Replace('-', '') } finally { $hasher.Dispose() }
            $seenByReader | Should -Be $previousHash
        } finally {
            $reader.Dispose()
        }

        Get-KaanFileHash -Path $target | Should -Not -Be $previousHash
        Test-Path -LiteralPath ($target + ".tmp") | Should -BeFalse
        Test-Path -LiteralPath ($target + ".bak") | Should -BeFalse
    }

    It "no longer overwrites the target in place" {
        $compileText = [IO.File]::ReadAllText((Join-Path $script:repoRoot "Compile.ps1"))
        $compileText | Should -Match '\[IO\.File\]::Replace\(\$temporaryPath, \$outputPath, \[NullString\]::Value\)'
        $compileText | Should -Not -Match '\[IO\.File\]::Copy\(\$temporaryPath'
    }
}

Describe "Start-KaanUtil.ps1" {
    BeforeAll {
        # A tree with the real launcher and a compiler that always fails
        $script:failingTree = Join-Path $TestDrive "launcher-failing-build"
        New-Item -ItemType Directory -Path $script:failingTree -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $script:repoRoot "Start-KaanUtil.ps1") -Destination $script:failingTree
        [IO.File]::WriteAllText((Join-Path $script:failingTree "Compile.ps1"), "exit 1`r`n")
        $script:failingLauncher = Join-Path $script:failingTree "Start-KaanUtil.ps1"
    }

    It "returns 3 for a failed build even when the caller stops on errors" {
        if (-not $script:windowsPowerShell) {
            Set-ItResult -Skipped -Because "powershell.exe is not available"
            return
        }

        $command = "`$ErrorActionPreference = 'Stop'; & '$($script:failingLauncher)' -DryRun; exit `$LASTEXITCODE"
        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command $command *> $null
        $LASTEXITCODE | Should -Be 3
    }

    It "keeps a target's exit code through the argument binder of KaanUtil-Baslat.cmd" {
        if (-not $script:windowsPowerShell) {
            Set-ItResult -Skipped -Because "powershell.exe is not available"
            return
        }

        # Reports like Start-KaanUtil.ps1 does, but without pinning the preference itself, so
        # only the binder decides whether Write-Error throws
        $binderTarget = Join-Path $TestDrive "binder-target.ps1"
        [IO.File]::WriteAllText($binderTarget, "param([switch]`$DryRun)`r`nWrite-Error 'stand-in build failure'`r`nexit 3`r`n")

        $binderPrefix = '"!PSEXE!" -NoProfile -NoLogo -ExecutionPolicy Bypass -Command "'
        $binderLine = @([IO.File]::ReadAllLines((Join-Path $script:repoRoot "KaanUtil-Baslat.cmd")) | Where-Object {
            $_.StartsWith($binderPrefix + '$ErrorActionPreference', [StringComparison]::Ordinal)
        })
        $binderLine.Count | Should -Be 1
        $binderCommand = $binderLine[0].Substring($binderPrefix.Length)
        $binderCommand = $binderCommand.Substring(0, $binderCommand.Length - 1)

        $savedVariables = @{}
        $binderVariables = @{
            KAANUTIL_SCRIPT_PATH = $binderTarget
            KAANUTIL_ARG_START   = "1"
            KAANUTIL_ARG_COUNT   = "1"
            KAANUTIL_ARG_1       = "-DryRun"
            KAANUTIL_FWD_ACTION  = $null
        }
        foreach ($name in $binderVariables.Keys) {
            $savedVariables[$name] = [Environment]::GetEnvironmentVariable($name)
            [Environment]::SetEnvironmentVariable($name, $binderVariables[$name])
        }
        try {
            & $script:windowsPowerShell -NoProfile -NoLogo -NonInteractive -ExecutionPolicy Bypass -Command $binderCommand *> $null
            $binderExitCode = $LASTEXITCODE
        } finally {
            foreach ($name in $savedVariables.Keys) {
                [Environment]::SetEnvironmentVariable($name, $savedVariables[$name])
            }
        }

        $binderExitCode | Should -Be 3
    }

    It "does not rebuild for files the compiler never reads" {
        if (-not $script:windowsPowerShell) {
            Set-ItResult -Skipped -Because "powershell.exe is not available"
            return
        }

        $tree = Join-Path $TestDrive "launcher-staleness"
        foreach ($folder in @("functions", "config", "scripts", "xaml", "output", "tools\Logs", "tools\State", "assets\offline")) {
            New-Item -ItemType Directory -Path (Join-Path $tree $folder) -Force | Out-Null
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot "Start-KaanUtil.ps1") -Destination $tree
        # The stand-in compiler only records that it ran
        [IO.File]::WriteAllText((Join-Path $tree "Compile.ps1"), "[IO.File]::WriteAllText((Join-Path `$PSScriptRoot 'compiled.marker'), 'x')`r`nexit 0`r`n")
        [IO.File]::WriteAllText((Join-Path $tree "scripts\start.ps1"), "#")
        [IO.File]::WriteAllText((Join-Path $tree "output\KaanUtil.ps1"), "# KaanCompileInputs: functions=0;config=0;locales=0`r`n[CmdletBinding()]param()`r`nexit 0`r`n")
        $past = [DateTime]::UtcNow.AddHours(-1)
        Get-ChildItem -LiteralPath $tree -Recurse -File | ForEach-Object { $_.LastWriteTimeUtc = $past }
        (Get-Item -LiteralPath (Join-Path $tree "output\KaanUtil.ps1")).LastWriteTimeUtc = [DateTime]::UtcNow

        # What DriverManager.ps1 writes next to itself, and an asset the compiler does not embed
        $future = [DateTime]::UtcNow.AddMinutes(5)
        foreach ($written in @("tools\Logs\DriverManager.log", "tools\State\DriverManager-state.json", "assets\offline\other.zip")) {
            $writtenPath = Join-Path $tree $written
            [IO.File]::WriteAllText($writtenPath, "x")
            (Get-Item -LiteralPath $writtenPath).LastWriteTimeUtc = $future
        }
        $marker = Join-Path $tree "compiled.marker"

        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $tree "Start-KaanUtil.ps1") *> $null
        $LASTEXITCODE | Should -Be 0
        Test-Path -LiteralPath $marker | Should -BeFalse

        # A file the compiler does embed still triggers the build
        $embedded = Join-Path $tree "tools\DriverManager.ps1"
        [IO.File]::WriteAllText($embedded, "#")
        (Get-Item -LiteralPath $embedded).LastWriteTimeUtc = $future
        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $tree "Start-KaanUtil.ps1") *> $null
        Test-Path -LiteralPath $marker | Should -BeTrue
    }
}

Describe "Compiled application catalog" {
    It "holds every app exactly once, as WPFInstall<key>" {
        $tokens = $null
        $parseErrors = $null
        $compiledAst = [System.Management.Automation.Language.Parser]::ParseFile($script:compiledPath, [ref]$tokens, [ref]$parseErrors)
        @($parseErrors).Count | Should -Be 0

        $applicationsStatement = @($compiledAst.EndBlock.Statements | Where-Object {
            $_.Extent.Text.StartsWith('$sync.configs.applications = @' + "'")
        })
        $applicationsStatement.Count | Should -Be 1

        $mainText = [IO.File]::ReadAllText((Join-Path $script:buildRoot "scripts\main.ps1"))
        $catalogRegion = [regex]::Match($mainText, '(?s)#region KaanAppCatalog(?<code>.*?)#endregion KaanAppCatalog')
        $catalogRegion.Success | Should -BeTrue

        $sync = @{ configs = @{} }
        . ([scriptblock]::Create($applicationsStatement[0].Extent.Text))
        . ([scriptblock]::Create($catalogRegion.Groups["code"].Value))

        $sourceApps = @((Get-Content -LiteralPath (Join-Path $script:repoRoot "config\applications.json") -Raw | ConvertFrom-Json).PSObject.Properties)
        $sourceApps.Count | Should -BeGreaterThan 0
        $sync.configs.applicationsHashtable.Count | Should -Be $sourceApps.Count
        @($sync.configs.applications.PSObject.Properties).Count | Should -Be $sourceApps.Count
        @($sync.configs.applicationsHashtable.Keys | Where-Object { -not $_.StartsWith("WPFInstall", [StringComparison]::Ordinal) }).Count | Should -Be 0
        @($sync.configs.applicationsHashtable.Keys | Where-Object { $_.StartsWith("WPFInstallWPFInstall", [StringComparison]::OrdinalIgnoreCase) }).Count | Should -Be 0
        foreach ($sourceApp in $sourceApps) {
            $sync.configs.applicationsHashtable.ContainsKey("WPFInstall$($sourceApp.Name)") | Should -BeTrue
        }
    }
}

Describe "Compiled command line" {
    BeforeAll {
        # The compiled param block, run on its own: binding is tested without ever reaching
        # the elevation prompt or the body of the real script
        $tokens = $null
        $parseErrors = $null
        $compiledAst = [System.Management.Automation.Language.Parser]::ParseFile($script:compiledPath, [ref]$tokens, [ref]$parseErrors)
        $paramBlock = $compiledAst.ParamBlock
        $attributes = ($paramBlock.Attributes | ForEach-Object { $_.Extent.Text }) -join [Environment]::NewLine
        $script:bindingStub = Join-Path $TestDrive "binding-stub.ps1"
        $stubText = $attributes + [Environment]::NewLine + $paramBlock.Extent.Text + [Environment]::NewLine + '$PSBoundParameters'
        [IO.File]::WriteAllText($script:bindingStub, $stubText, (New-Object System.Text.UTF8Encoding($true)))
        $script:compiledParameters = @($paramBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
    }

    It "declares every documented switch" {
        foreach ($name in $script:documentedParameters) {
            $script:compiledParameters | Should -Contain $name
        }
    }

    It "binds every documented switch together" {
        $bound = & $script:bindingStub -Config "x.json" -Preset "Gaming" -Offline -DryRun -Action "QuickTweak" -Terminal -TUI -Gui -ApplyAll -Undo -OnlyApps "brave,7zip" -Unattended
        foreach ($name in $script:documentedParameters) {
            $bound.ContainsKey($name) | Should -BeTrue -Because "-$name must reach the script"
        }
    }

    It "rejects unknown names and stray positional values instead of dropping them" {
        { & $script:bindingStub -NoSuchSwitch } | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
        { & $script:bindingStub "stray" } | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
    }

    It "accepts any preset name at binding time (preset.json decides)" {
        $bound = & $script:bindingStub -Preset "KaanGamer"
        $bound["Preset"] | Should -Be "KaanGamer"
    }

    It "is forwarded in full by Start-KaanUtil.ps1" {
        $launcher = Get-Command -Name (Join-Path $script:repoRoot "Start-KaanUtil.ps1") -CommandType ExternalScript
        foreach ($name in $script:compiledParameters) {
            $launcher.Parameters.ContainsKey($name) | Should -BeTrue -Because "Start-KaanUtil.ps1 must accept -$name to forward it"
        }
    }

    It "exits with 4 for an unknown -Action before asking for elevation" {
        if (-not $script:windowsPowerShell) {
            Set-ItResult -Skipped -Because "powershell.exe is not available"
            return
        }

        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:compiledPath -Action "NoSuchAction" *> $null
        $LASTEXITCODE | Should -Be 4
    }

    It "exits with 4 for conflicting modes before asking for elevation" {
        if (-not $script:windowsPowerShell) {
            Set-ItResult -Skipped -Because "powershell.exe is not available"
            return
        }

        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:compiledPath -Gui -Terminal *> $null
        $LASTEXITCODE | Should -Be 4
        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:compiledPath -Action "CpuParking" -Preset "Gaming" *> $null
        $LASTEXITCODE | Should -Be 4
        & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:compiledPath -Unattended *> $null
        $LASTEXITCODE | Should -Be 4
    }
}

Describe "Get-KaanAssetPath" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")

        $script:assetRoot = Join-Path $TestDrive "asset-root"
        $offlineFolder = Join-Path $script:assetRoot "assets\offline"
        New-Item -ItemType Directory -Path $offlineFolder -Force | Out-Null
        $script:assetFile = Join-Path $offlineFolder "sample.bin"
        [IO.File]::WriteAllBytes($script:assetFile, [byte[]](1..200))
        [IO.File]::WriteAllBytes((Join-Path $offlineFolder "unlisted.bin"), [byte[]](1..10))
        $assetHash = (Get-FileHash -LiteralPath $script:assetFile -Algorithm SHA256).Hash
        $script:manifestText = @{
            assets = @(
                @{ file = "sample.bin"; sha256 = $assetHash; size = 200 },
                @{ file = "tampered.bin"; sha256 = ("0" * 64); size = 10 }
            )
        } | ConvertTo-Json -Depth 4
        [IO.File]::WriteAllText((Join-Path $offlineFolder "manifest.json"), $script:manifestText)
        [IO.File]::WriteAllBytes((Join-Path $offlineFolder "tampered.bin"), [byte[]](1..10))
    }

    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{ KaanRoot = $script:assetRoot })
    }

    AfterAll {
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }

    It "resolves a path under the KaanUtil root without verification" {
        Get-KaanAssetPath -RelativePath "assets\offline\unlisted.bin" | Should -Be (Join-Path $script:assetRoot "assets\offline\unlisted.bin")
    }

    It "returns a verified path when the manifest hash matches (manifest read from disk)" {
        Get-KaanAssetPath -RelativePath "assets/offline/sample.bin" -Verify | Should -Be $script:assetFile
    }

    It "uses the embedded manifest when one is present" {
        $sync.KaanOfflineManifest = $script:manifestText | ConvertFrom-Json
        Get-KaanAssetPath -RelativePath "sample.bin" -Verify | Should -Be $script:assetFile
    }

    It "returns null for a hash mismatch, an unlisted file, a missing file and path traversal" {
        Get-KaanAssetPath -RelativePath "assets\offline\tampered.bin" -Verify -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Get-KaanAssetPath -RelativePath "assets\offline\unlisted.bin" -Verify -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Get-KaanAssetPath -RelativePath "assets\offline\absent.bin" -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Get-KaanAssetPath -RelativePath "..\outside.bin" -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Get-KaanAssetPath -RelativePath "C:\Windows\win.ini" -WarningAction SilentlyContinue | Should -BeNullOrEmpty
    }

    It "returns null when the root is unknown" {
        $sync.KaanRoot = $null
        Get-KaanAssetPath -RelativePath "assets\offline\sample.bin" -WarningAction SilentlyContinue | Should -BeNullOrEmpty
    }
}

Describe "Resolve-KaanBundledScript" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Resolve-KaanBundledScript.ps1")
        # The hardened ProgramData folder, inside the test drive
        function Get-KaanSecureStagingDirectory {
            param($Name, $Component)
            $folder = Join-Path $TestDrive "programdata\KaanToolbox\$Name"
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            $folder
        }
        $script:bundleRoot = Join-Path $TestDrive "bundle-root"
        New-Item -ItemType Directory -Path (Join-Path $script:bundleRoot "tools") -Force | Out-Null
        [IO.File]::WriteAllText((Join-Path $script:bundleRoot "tools\DriverManager.ps1"), "'on disk'")
        $script:embeddedText = "# gomulu kopya: Surucu Yoneticisi"
        $script:previousLocalAppData = $env:LOCALAPPDATA
        $script:previousTemp = $env:TEMP
        $script:previousTmp = $env:TMP
    }

    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{
            KaanRoot = $script:bundleRoot
            KaanEmbeddedScripts = @{ "KaanProfile.ps1" = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($script:embeddedText)) }
        })
        # Keep every decoded copy inside the test drive
        $env:LOCALAPPDATA = Join-Path $TestDrive "localappdata"
        $testTemp = Join-Path $TestDrive "temp"
        New-Item -ItemType Directory -Path $testTemp -Force | Out-Null
        $env:TEMP = $testTemp
        $env:TMP = $testTemp
    }

    AfterEach {
        $env:LOCALAPPDATA = $script:previousLocalAppData
        $env:TEMP = $script:previousTemp
        $env:TMP = $script:previousTmp
    }

    AfterAll {
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }

    It "prefers the copy in the KaanUtil folder" {
        Resolve-KaanBundledScript -Name "DriverManager.ps1" | Should -Be (Join-Path $script:bundleRoot "tools\DriverManager.ps1")
    }

    It "decodes the embedded copy with a UTF-8 BOM when the folder has none" {
        $path = Resolve-KaanBundledScript -Name "KaanProfile.ps1"

        $path | Should -Be (Join-Path $TestDrive "programdata\KaanToolbox\bin\KaanProfile.ps1")
        Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA "KaanUtil\bin\KaanProfile.ps1") | Should -BeFalse
        $bytes = [IO.File]::ReadAllBytes($path)
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeTrue
        [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | Should -Be $script:embeddedText
    }

    It "uses the hardened folder in DryRun too, since a DryRun still starts the helper elevated" {
        $env:LOCALAPPDATA = Join-Path $TestDrive "localappdata-dryrun"
        $sync.DryRun = $true
        $path = Resolve-KaanBundledScript -Name "KaanProfile.ps1"

        $path | Should -Be (Join-Path $TestDrive "programdata\KaanToolbox\bin\KaanProfile.ps1")
        Test-Path -LiteralPath (Join-Path $env:TEMP "KaanUtil\bin\KaanProfile.ps1") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA "KaanUtil\bin\KaanProfile.ps1") | Should -BeFalse
    }

    It "extracts nothing when the hardened folder cannot be prepared" {
        Mock Get-KaanSecureStagingDirectory { $null }
        $sync.KaanEmbeddedScripts = @{ "DriverManager.ps1" = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("'embedded'")) }
        $sync.KaanRoot = $null

        Resolve-KaanBundledScript -Name "DriverManager.ps1" -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA "KaanUtil\bin\DriverManager.ps1") | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $env:TEMP "KaanUtil\bin\DriverManager.ps1") | Should -BeFalse
    }

    It "returns null when neither copy exists" {
        $sync.KaanEmbeddedScripts = @{}
        Resolve-KaanBundledScript -Name "KaanProfile.ps1" -WarningAction SilentlyContinue | Should -BeNullOrEmpty
    }
}
