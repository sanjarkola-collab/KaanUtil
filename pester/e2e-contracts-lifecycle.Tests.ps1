#===========================================================================
# Tests - E2E Architectural Contracts, Lifecycle & Performance Safety
# Features: 8 (Naming Alignment), 9 (Dispatcher Shutdown), 10 (Thread Marshaling),
#           11 (CIM Dedup), 12 (CIM Memoization), 13 (Async Startup)
# Tiers: Tier 1 (Feature Coverage) & Tier 2 (Boundary & Concurrency Safety)
#===========================================================================

BeforeDiscovery {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $mismatchedFiles = @(
        'Invoke-KaanPackageCache.ps1',
        'Invoke-WinUtilISO.ps1',
        'Invoke-WinUtilISOUSB.ps1',
        'Set-KaanDnsState.ps1',
        'Set-KaanEndpointState.ps1',
        'Set-KaanRegistryGuard.ps1',
        'Set-KaanUpdateTaskState.ps1'
    )
    $targetHandlers = @(
        'functions\private\Find-TweaksByNameOrDescription.ps1',
        'functions\private\Find-AppsByNameOrDescription.ps1',
        'functions\private\Add-SelectedAppsMenuItem.ps1'
    )
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

Describe "E2E Architectural Contracts, Lifecycle & Performance Safety" {

    Describe "Feature 8: Private Function Naming Contract Alignment" {
        foreach ($fileName in $mismatchedFiles) {
            It "verifies that $fileName defines a function matching its base name" -TestCases @(@{ FileName = $fileName }) {
                param($FileName)
                $filePath = Join-Path $script:repoRoot "functions\private\$FileName"
                $baseName = [System.IO.Path]::GetFileNameWithoutExtension($FileName)
                $tokens = $null
                $errors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($filePath, [ref]$tokens, [ref]$errors)
                $errors.Count | Should -Be 0

                $matchingFunction = $ast.Find({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                        $node.Name -eq $baseName
                }, $true)

                $matchingFunction | Should -Not -BeNullOrEmpty -Because "$FileName must define primary entry function $baseName"
            }
        }
    }

    Describe "Feature 9: UI Dispatcher Shutdown Safety" {
        foreach ($relPath in $targetHandlers) {
            It "guards Dispatcher.Invoke with Test-WinUtilUIAlive or shutdown check in $relPath" -TestCases @(@{ RelPath = $relPath }) {
                param($RelPath)
                $filePath = Join-Path $script:repoRoot $RelPath
                $content = Get-Content -LiteralPath $filePath -Raw
                $isGuarded = ($content -match 'Test-WinUtilUIAlive' -or $content -match 'HasShutdownStarted' -or $content -match 'OperationCanceledException')
                $isGuarded | Should -BeTrue -Because "$RelPath must protect against dispatcher shutdown crashes"
            }
        }
    }

    Describe "Feature 10: Cross-Thread Marshaling in Reset-WPFCheckBoxes" {
        It "guards against non-STA cross-thread access in Reset-WPFCheckBoxes AST" {
            $path = Join-Path $script:repoRoot "functions\private\Reset-WPFCheckBoxes.ps1"
            $content = Get-Content -LiteralPath $path -Raw
            $hasThreadCheck = ($content -match 'CheckAccess' -or $content -match 'Invoke-WPFUIThread')
            $hasThreadCheck | Should -BeTrue -Because "Reset-WPFCheckBoxes must marshal to STA thread when called off-thread"
        }
    }

    Describe "Feature 11: Stealer Hunter CIM Process De-duplication" {
        It "queries Win32_Process at most ONCE in Invoke-KaanStealerHunter AST" {
            $path = Join-Path $script:repoRoot "functions\public\Invoke-KaanStealerHunter.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0

            $cimProcessQueries = @($ast.FindAll({
                param($node)
                if ($node -is [System.Management.Automation.Language.CommandAst]) {
                    $cmdName = $node.GetCommandName()
                    if ($cmdName -in @('Get-CimInstance', 'gcim')) {
                        $extent = $node.Extent.Text
                        return ($extent -match 'Win32_Process')
                    }
                }
                return $false
            }, $true))

            $cimProcessQueries.Count | Should -BeLessOrEqual 1 -Because "Win32_Process should not be enumerated twice in a single scan"
        }
    }

    Describe "Feature 12: Session-Scoped CIM Hardware Memoization" {
        It "provides Get-KaanCachedCimInstance helper or shared hardware memoization" {
            $helperPath = Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1"
            $exists = Test-Path -LiteralPath $helperPath
            if (-not $exists) {
                $found = $false
                $allPrivate = Get-ChildItem (Join-Path $script:repoRoot "functions\private") -Filter "*.ps1"
                foreach ($f in $allPrivate) {
                    $text = Get-Content -LiteralPath $f.FullName -Raw
                    if ($text -match 'function\s+Get-KaanCachedCimInstance') {
                        $found = $true
                        break
                    }
                }
                $found | Should -BeTrue -Because "Get-KaanCachedCimInstance helper should be implemented for session hardware caching"
            } else {
                $exists | Should -BeTrue
            }
        }

        It "invokes Get-KaanCachedCimInstance at runtime without parameter metadata errors" {
            $helperPath = Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1"
            . $helperPath

            # Invocation must not throw ParameterNameAlreadyExistsForCommand or metadata error
            { Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' } | Should -Not -Throw
        }

        It "caches CIM instances and updates cache when -Refresh is passed" {
            $helperPath = Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1"
            . $helperPath

            $firstCall = Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem'
            $firstCall | Should -Not -BeNullOrEmpty

            $secondCall = Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem'
            [object]::ReferenceEquals($firstCall, $secondCall) | Should -BeTrue -Because "Subsequent calls without -Refresh must return memoized instance"

            $refreshedCall = Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -Refresh
            $refreshedCall | Should -Not -BeNullOrEmpty
        }

        It "returns null gracefully when ClassName is empty or whitespace" {
            $helperPath = Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1"
            . $helperPath

            $nullResult = Get-KaanCachedCimInstance -ClassName ''
            $nullResult | Should -BeNullOrEmpty
        }
    }

    Describe "Feature 13: Asynchronous Startup Connectivity Check" {
        It "does not block main startup synchronously on Test-KaanInternetConnection in scripts/main.ps1" {
            $path = Join-Path $script:repoRoot "scripts\main.ps1"
            $content = Get-Content -LiteralPath $path -Raw
            $hasSyncBlock = ($content -match '(?m)^\s*Test-KaanInternetConnection\s+-TimeoutMilliseconds')
            $hasSyncBlock | Should -BeFalse -Because "Startup probe should be asynchronous to prevent GUI startup hangs"
        }
    }
}
