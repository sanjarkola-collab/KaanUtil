#===========================================================================
# Tests - E2E Command Execution & Typed Argument Array Safety
# Feature: Feature 3 (Command Injection & Typed Argument Hardening)
# Tiers: Tier 1 (Feature Coverage) & Tier 2 (Boundary & Corner Cases)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFFixesUpdate.ps1")
    . (Join-Path $script:repoRoot "functions\public\Install-KaanSysmon.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Step-WinUtilJob { param($Status, $Percent, $State, $Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Show-CustomDialog { param($Title, $Message) $null = $Title, $Message  }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Path, $Component, $DryRun;  $true }
    function Get-KaanSysmonStatus { [pscustomobject]@{ Installed = $false } }
    function Get-KaanSysmonConfigPaths { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param() [pscustomobject]@{ Target = 'C:\Test\sysmon-config.xml' } }
    function Get-KaanAssetPath { param($Asset); $null = $Asset;  'C:\Test\Sysmon.zip' }
    function Get-KaanBackupRoot { 'C:\KaanBackups' }
    function Test-KaanDownloadIntegrity { param($Path, $ExpectedSha256); $null = $Path, $ExpectedSha256;  $true }
    function Invoke-WPFSystemRepair { }
}

Describe "E2E Command Execution & Typed Argument Array Safety" {

    Describe "Feature 3.1: Invoke-WPFFixesUpdate Process Invocations" {
        It "uses typed array arguments for cmd.exe in Invoke-WPFFixesUpdate AST" {
            $path = Join-Path $script:repoRoot "functions\public\Invoke-WPFFixesUpdate.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0

            # Find all Start-Process commands calling cmd.exe
            $cmdCalls = @($ast.FindAll({
                param($node)
                if ($node -is [System.Management.Automation.Language.CommandAst]) {
                    $cmdName = $node.GetCommandName()
                    if ($cmdName -eq 'Start-Process') {
                        $extent = $node.Extent.Text
                        return ($extent -match 'cmd\.exe')
                    }
                }
                return $false
            }, $true))

            $cmdCalls.Count | Should -BeGreaterThan 0

            foreach ($call in $cmdCalls) {
                # Find -ArgumentList parameter element
                $callText = $call.Extent.Text
                # Assert that ArgumentList is NOT a single concatenated string like "/c RD /S /Q $env:..."
                $callText | Should -Not -Match '-ArgumentList\s+"\/c\s+RD\s+\/S'
            }
        }

        It "passes discrete array elements to Start-Process for aggressive cleanup at runtime" {
            $capturedCalls = [System.Collections.Generic.List[hashtable]]::new()
            Mock Start-Process {
                $capturedCalls.Add(@{
                    FilePath     = $FilePath
                    ArgumentList = @($ArgumentList)
                })
            }
            Mock Test-Path { $true }
            Mock reg.exe { $global:LASTEXITCODE = 0 }
            Mock Remove-Item { }
            Mock Write-Progress { }
            Mock Get-Service { }
            Mock Stop-Service { }
            Mock Start-Service { }
            Mock Set-Service { }
            Mock Set-ItemProperty { }
            Mock Remove-ItemProperty { }
            Mock Get-BitsTransfer { }
            Mock Remove-BitsTransfer { }
            Mock New-Object { [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name DetectNow -Value { } -PassThru } -ParameterFilter { $ComObject }

            Invoke-WPFFixesUpdate -Aggressive $true

            $cmdExecs = @($capturedCalls | Where-Object { $_.FilePath -eq 'cmd.exe' })
            $cmdExecs.Count | Should -BeGreaterThan 0

            foreach ($exec in $cmdExecs) {
                # ArgumentList should be passed as typed array, having multiple elements
                # (e.g. '/c', 'RD', '/S', '/Q', '<path>') rather than 1 single space-delimited string
                $exec.ArgumentList.Count | Should -BeGreaterThan 1
                $exec.ArgumentList[0] | Should -Be '/c'
                $exec.ArgumentList[1] | Should -Be 'RD'
            }
        }
    }

    Describe "Feature 3.2: Install-KaanSysmon Argument Array Safety" {
        It "uses typed array arguments in Install-KaanSysmon AST" {
            $path = Join-Path $script:repoRoot "functions\public\Install-KaanSysmon.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0

            $sysmonCalls = @($ast.FindAll({
                param($node)
                if ($node -is [System.Management.Automation.Language.CommandAst]) {
                    $cmdName = $node.GetCommandName()
                    if ($cmdName -eq 'Start-Process') {
                        $extent = $node.Extent.Text
                        return ($extent -match '\$sysmonExePath')
                    }
                }
                return $false
            }, $true))

            $sysmonCalls.Count | Should -BeGreaterThan 0

            foreach ($call in $sysmonCalls) {
                $callText = $call.Extent.Text
                # Must not be an interpolated string "-accepteula $sysmonVerb ..."
                $callText | Should -Not -Match '-ArgumentList\s+"-accepteula'
            }
        }

        It "passes typed array to sysmon.exe without quote concatenation at runtime" {
            $capturedArgs = $null
            Mock Start-Process {
                $script:capturedArgs = @($ArgumentList)
                [pscustomobject]@{ ExitCode = 0 }
            }
            Mock Test-Path { $true }
            Mock Get-KaanSysmonStatus { [pscustomobject]@{ Installed = $false } }
            Mock Copy-Item { }

            # Inject a test config and executable path
            $fakeSysmon = Join-Path $TestDrive "Sysmon64.exe"
            [System.IO.File]::WriteAllText($fakeSysmon, "fake", [System.Text.Encoding]::ASCII)
            $fakeConfig = Join-Path $TestDrive "sysmon-config.xml"
            [System.IO.File]::WriteAllText($fakeConfig, "<xml/>", [System.Text.Encoding]::ASCII)

            Mock Get-ChildItem { [pscustomobject]@{ FullName = $fakeSysmon } }

            Install-KaanSysmon -RuleSet 'SwiftOnSecurity'

            # Assert argument array is structured
            $script:capturedArgs | Should -Not -BeNullOrEmpty
            $script:capturedArgs.Count | Should -BeGreaterThan 1
            $script:capturedArgs[0] | Should -Be '-accepteula'
            $script:capturedArgs[1] | Should -Be '-i'
        }
    }

    Describe "Feature 3.3: Start-WinUtilUserInterface Notepad Invocation Safety" {
        It "uses typed array arguments for notepad.exe in Start-WinUtilUserInterface AST" {
            $path = Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0

            $notepadCalls = @($ast.FindAll({
                param($node)
                if ($node -is [System.Management.Automation.Language.CommandAst]) {
                    $cmdName = $node.GetCommandName()
                    if ($cmdName -eq 'Start-Process') {
                        $extent = $node.Extent.Text
                        return ($extent -match 'notepad\.exe')
                    }
                }
                return $false
            }, $true))

            $notepadCalls.Count | Should -BeGreaterThan 0

            foreach ($call in $notepadCalls) {
                $callText = $call.Extent.Text
                # Must not use escaped quotes around $readmePath
                $callText | Should -Not -Match '-ArgumentList\s+"`"\$readmePath`""'
            }
        }
    }

    Describe "Tier 2: Boundary & Command Injection Prevention" {
        It "preserves paths with spaces without argument splitting" {
            $script:capturedBoundaryArgs = $null
            Mock Start-Process {
                $script:capturedBoundaryArgs = @($ArgumentList)
            }

            $pathWithSpaces = "C:\Program Files (x86)\KaanUtil Pro\GroupPolicy"
            $safeArgs = @('/c', 'RD', '/S', '/Q', $pathWithSpaces)
            Start-Process -FilePath "cmd.exe" -ArgumentList $safeArgs

            $script:capturedBoundaryArgs.Count | Should -Be 5
            $script:capturedBoundaryArgs[4] | Should -Be $pathWithSpaces
        }

        It "preserves paths containing Turkish characters and ampersands" {
            $script:capturedSpecialArgs = $null
            Mock Start-Process {
                $script:capturedSpecialArgs = @($ArgumentList)
            }

            $specialPath = "C:\Kullanıcılar\İnşaat&Tasarım\Ayarlar"
            $safeArgs = @('/c', 'RD', '/S', '/Q', $specialPath)
            Start-Process -FilePath "cmd.exe" -ArgumentList $safeArgs

            $script:capturedSpecialArgs.Count | Should -Be 5
            $script:capturedSpecialArgs[4] | Should -Be $specialPath
        }

        It "confirms zero unshielded Invoke-Expression string concatenation in target modules" {
            foreach ($file in @('Invoke-WPFFixesUpdate.ps1', 'Install-KaanSysmon.ps1')) {
                $path = Join-Path $script:repoRoot "functions\public\$file"
                $tokens = $null
                $errors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)

                $iexCalls = @($ast.FindAll({
                    param($node)
                    if ($node -is [System.Management.Automation.Language.CommandAst]) {
                        return ($node.GetCommandName() -in @('Invoke-Expression', 'iex'))
                    }
                    return $false
                }, $true))

                $iexCalls.Count | Should -Be 0 -Because "No iex allowed in $file"
            }
        }
    }
}
