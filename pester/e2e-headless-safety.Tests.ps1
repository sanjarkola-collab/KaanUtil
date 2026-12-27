#===========================================================================
# Tests - E2E Headless Execution, Null Safety & State Error Handling
# Features: Feature 4 (Headless UI Null Protection) & Feature 5 (State Catch Hardening)
# Tiers: Tier 1 (Feature Coverage) & Tier 2 (Boundary & Corner Cases)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFtweaksbutton.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUIThread.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Description, $Parameters, $ScriptBlock) $null = $Name, $Description, $Parameters, $ScriptBlock  }
    function Test-KaanActionFailed { param($Result) return $Result -eq $false }
    function Set-KaanNetworkAdapterPolicy { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Mode, [switch]$Undo, [switch]$DryRun); $null = $Mode, $Undo, $DryRun;  return $false }
}

Describe "E2E Headless Execution & Error Handling Safety" {

    Describe "Feature 4: Headless UI Null Dereference Protection" {
        BeforeEach {
            $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        }

        AfterEach {
            Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
        }

        It "guards against direct .text dereference in Invoke-WPFtweaksbutton AST" {
            $path = Join-Path $script:repoRoot "functions\public\Invoke-WPFtweaksbutton.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0
            $null = $ast

            # The code should either call Test-WinUtilUIAlive or check $sync["WPFchangedns"] before .text
            $text = Get-Content -LiteralPath $path -Raw
            $text | Should -Not -Match '(?m)^\s*\$dnsProvider\s*=\s*\$sync\["WPFchangedns"\]\.text'
        }

        It "executes safely without error when `$sync has no WPFchangedns control (headless mode)" {
            Set-Variable -Name 'sync' -Scope Global -Value (@{
                selectedTweaks = @('WPFTweaksDisableTelemetry')
            })

            { Invoke-WPFtweaksbutton } | Should -Not -Throw
        }

        It "defaults dnsProvider to 'Default' when control is absent" {
            $capturedJobParams = $null
            Mock Start-WinUtilJob {
                $script:capturedJobParams = $Parameters
            }
            Set-Variable -Name 'sync' -Scope Global -Value (@{
                selectedTweaks = @('WPFTweaksDisableTelemetry')
            })

            Invoke-WPFtweaksbutton

            $script:capturedJobParams | Should -Not -BeNullOrEmpty
            $script:capturedJobParams.DnsProvider | Should -Be 'Default'
        }

        It "reads .text properly when control is populated on active UI" {
            $capturedJobParams = $null
            Mock Start-WinUtilJob {
                $script:capturedJobParams = $Parameters
            }
            $mockDnsControl = [pscustomobject]@{ text = 'Cloudflare' }
            Set-Variable -Name 'sync' -Scope Global -Value (@{
                selectedTweaks = @('WPFTweaksDisableTelemetry')
                WPFchangedns   = $mockDnsControl
                Form           = [pscustomobject]@{
                    Dispatcher = [pscustomobject]@{ HasShutdownStarted = $false }
                }
            })

            Invoke-WPFtweaksbutton

            $script:capturedJobParams.DnsProvider | Should -Be 'Cloudflare'
        }

        It "displays warning and exits early when 0 tweaks selected and DNS is Default" {
            $messageShown = $false
            Mock Show-WinUtilMessage {
                $script:messageShown = $true
            }
            Set-Variable -Name 'sync' -Scope Global -Value (@{
                selectedTweaks = @()
            })

            Invoke-WPFtweaksbutton

            $script:messageShown | Should -BeTrue
        }
    }

    Describe "Feature 5: State Reading Error Handling Hardening" {
        BeforeEach {
            $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        }

        AfterEach {
            Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
        }

        It "contains zero empty catch blocks in Invoke-KaanCrysisTweak AST" {
            $path = Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0
            $null = $ast

            $emptyCatches = @($ast.FindAll({
                param($node)
                if ($node -is [System.Management.Automation.Language.CatchClauseAst]) {
                    return ($node.Body.Statements.Count -eq 0)
                }
                return $false
            }, $true))

            $emptyCatches.Count | Should -Be 0 -Because "Empty catch blocks mask state corruption in Invoke-KaanCrysisTweak"
        }

        It "logs structured warning when network adapter policy state file is corrupted" {
            $logs = [System.Collections.Generic.List[string]]::new()
            Mock Write-KaanUiLog {
                $logs.Add("$Level`: $Message")
            }
            Mock Write-WinUtilLog {
                $logs.Add("$Level`: $Message")
            }

            $fakeStateDir = Join-Path $TestDrive "corrupt_state"
            $null = New-Item -ItemType Directory -Path $fakeStateDir -Force
            $fakeStateFile = Join-Path $fakeStateDir "network-adapter-policy.json"
            # Corrupted malformed JSON payload
            [System.IO.File]::WriteAllText($fakeStateFile, "{ invalid json corrupt content !!!", [System.Text.Encoding]::UTF8)

            Set-Variable -Name 'sync' -Scope Global -Value (@{
                winutildir = (Join-Path $TestDrive "corrupt_state_root")
            })
            $stateDir = Join-Path (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).winutildir "state"
            $null = New-Item -ItemType Directory -Path $stateDir -Force
            [System.IO.File]::WriteAllText((Join-Path $stateDir "network-adapter-policy.json"), "{ invalid json corrupt content !!!", [System.Text.Encoding]::UTF8)

            $null = Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksDisableNicPowerSaving' -Undo

            # Should log a warning about corrupted state rather than silently swallowing
            $warningLogs = @($logs | Where-Object { $_ -match 'WARN' -or $_ -match 'ERROR' -or $_ -match 'bozuk|okunamadi|hata|corrupt' })
            $warningLogs.Count | Should -BeGreaterThan 0
        }

        It "parses valid state file successfully and proceeds" {
            $fakeStateDir = Join-Path $TestDrive "valid_state_root\state"
            $null = New-Item -ItemType Directory -Path $fakeStateDir -Force
            $validJson = '{"PowerSaving":[{"Adapter":"Ethernet","Value":1}]}'
            [System.IO.File]::WriteAllText((Join-Path $fakeStateDir "network-adapter-policy.json"), $validJson, [System.Text.Encoding]::UTF8)

            Set-Variable -Name 'sync' -Scope Global -Value (@{
                winutildir = (Join-Path $TestDrive "valid_state_root")
            })

            { Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksDisableNicPowerSaving' -Undo } | Should -Not -Throw
        }
    }
}
