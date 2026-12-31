#===========================================================================
# Tests - Turkish culture (tr-TR) case-insensitive matching
#===========================================================================
# Under tr-TR, culture-aware case folding maps 'I' to dotless 'ı' (U+0131), so
# -match, -like and [regex] IgnoreCase miss an upper-case 'I' in the input
# against a lower-case 'i' in the pattern, and the reverse. Every test below
# runs with CurrentCulture = tr-TR and feeds its function an input that the
# pre-fix code did not match.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    # Nested and profile functions are not reachable by dot-sourcing their file, so their
    # source text is lifted out of the AST and defined here - the code under test, verbatim.
    function Get-KaanTrTestFunctionText {
        param (
            [Parameter(Mandatory)][string]$Path,
            [Parameter(Mandatory)][string]$Name
        )

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
        if ($errors.Count -gt 0) {
            throw "Unable to parse $Path`: $($errors[0].Message)"
        }

        $functionAst = $ast.Find({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $Name
        }, $true)
        if (-not $functionAst) {
            throw "Unable to find function $Name in $Path."
        }
        return $functionAst.Extent.Text
    }
}

Describe "Turkish culture (tr-TR) case-insensitive matching" {
    BeforeEach {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
    }

    Describe "tr-TR case folding" {
        It "reproduces the dotless-i trap on this runtime" {
            [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -Be 'tr-TR'
            ('DRIVERVER' -match 'driverver') | Should -BeFalse
            [regex]::IsMatch('DRIVERVER', 'driverver', 'IgnoreCase, CultureInvariant') | Should -BeTrue
        }
    }

    Describe "Win11 Creator INF parsing under tr-TR" {
        BeforeAll {
            $isoScriptPath = Join-Path $script:repoRoot "functions\private\Invoke-WinUtilISOScript.ps1"
            foreach ($name in 'Test-WinUtilISOStorageDriver', 'Get-WinUtilISODriverProvider', 'Get-WinUtilISODriverPackageVersion') {
                . ([scriptblock]::Create((Get-KaanTrTestFunctionText -Path $isoScriptPath -Name $name)))
            }
            $Logger = { param($Message) $null = $Message }
            $null = $Logger

            function New-KaanTrTestInf {
                [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
                param ([string]$Name, [string[]]$Lines)
                $path = Join-Path $TestDrive $Name
                [System.IO.File]::WriteAllText($path, ($Lines -join "`r`n"), [System.Text.Encoding]::ASCII)
                return [System.IO.FileInfo]$path
            }
        }

        It "treats Class=ScsiAdapter as a storage driver" {
            $inf = New-KaanTrTestInf -Name 'controller.inf' -Lines @('[Version]', 'Class=ScsiAdapter')
            Test-WinUtilISOStorageDriver -InfFile $inf | Should -BeTrue
        }

        It "still rejects a non-storage class" {
            $inf = New-KaanTrTestInf -Name 'network.inf' -Lines @('[Version]', 'Class=Net')
            Test-WinUtilISOStorageDriver -InfFile $inf | Should -BeFalse
        }

        It "reads the provider from an upper-case PROVIDER key" {
            $inf = New-KaanTrTestInf -Name 'device.inf' -Lines @('[Version]', 'Class=Net', 'PROVIDER=Contoso')
            Get-WinUtilISODriverProvider -InfFile $inf | Should -Be 'contoso'
        }

        It "reads the version from an upper-case DRIVERVER key" {
            $inf = New-KaanTrTestInf -Name 'caps.inf' -Lines @('[Version]', 'Class=Net', 'DRIVERVER=1/1/2021,2.0.0.0')
            (Get-WinUtilISODriverPackageVersion -InfFile $inf).Version | Should -Be ([version]'2.0.0.0')
        }
    }

    Describe "Invoke-KaanSystemDoctor WMI check under tr-TR" {
        BeforeAll {
            . (Join-Path $script:repoRoot "functions\public\Invoke-KaanSystemDoctor.ps1")
            # Shadows winmgmt.exe; functions resolve before applications. The two CDXML
            # cmdlets are shadowed too: Pester cannot build a mock proxy for them on 5.1.
            function winmgmt { $script:winmgmtOutput }
            function Clear-DnsClientCache { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
            function Get-PhysicalDisk { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
        }

        BeforeEach {
            Mock Get-Service { }
        }

        It "accepts winmgmt's English 'is consistent' as healthy" {
            $script:winmgmtOutput = 'WMI repository is consistent'
            (Invoke-KaanSystemDoctor -DryRun).WmiRepositoryHealthy | Should -BeTrue
        }

        It "does not accept 'is inconsistent' as healthy" {
            $script:winmgmtOutput = 'WMI repository is inconsistent'
            (Invoke-KaanSystemDoctor -DryRun).WmiRepositoryHealthy | Should -BeFalse
        }

        It "accepts the Turkish 'tutarlı' as healthy" {
            $script:winmgmtOutput = "WMI deposu tutarl$([char]0x131)"
            (Invoke-KaanSystemDoctor -DryRun).WmiRepositoryHealthy | Should -BeTrue
        }
    }

    Describe "Get-KaanDpcLatency counter parsing under tr-TR" {
        BeforeAll {
            . (Join-Path $script:repoRoot "functions\public\Get-KaanDpcLatency.ps1")
        }

        It "reads the interrupt counters from Get-Counter's lower-case paths" {
            Mock Get-Counter {
                [pscustomobject]@{
                    CounterSamples = @(
                        [pscustomobject]@{ Path = '\\kaan-pc\processor information(_total)\% dpc time'; CookedValue = 0.5 },
                        [pscustomobject]@{ Path = '\\kaan-pc\processor information(_total)\% interrupt time'; CookedValue = 1.25 },
                        [pscustomobject]@{ Path = '\\kaan-pc\processor information(_total)\dpcs queued/sec'; CookedValue = 120 },
                        [pscustomobject]@{ Path = '\\kaan-pc\processor information(_total)\interrupts/sec'; CookedValue = 4800 }
                    )
                }
            }

            $report = Get-KaanDpcLatency

            $report.InterruptTimePercent | Should -Be 1.25
            $report.InterruptRatePerSec | Should -Be 4800
            $report.DpcTimePercent | Should -Be 0.5
            $report.DpcRatePerSec | Should -Be 120
        }
    }

    Describe "Find-AppsByNameOrDescription under tr-TR" {
        BeforeAll {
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
            . (Join-Path $script:repoRoot "functions\private\Find-AppsByNameOrDescription.ps1")
            . (Join-Path $script:repoRoot "functions\private\ConvertTo-WinUtilSearchKey.ps1")
        }

        AfterAll {
            $script:sync = $null
        }

        It "finds Rufus by the 'ISO' in its description when the user types 'iso'" {
            $rufus = [pscustomobject]@{ Tag = 'WPFInstallrufus'; Visibility = $null }
            $git = [pscustomobject]@{ Tag = 'WPFInstallgit'; Visibility = $null }
            $label = [pscustomobject]@{ Content = '- Utilities'; Tag = 'Utilities'; Visibility = $null }
            $wrapPanel = [pscustomobject]@{ Children = @($rufus, $git); Visibility = $null }
            $category = [pscustomobject]@{ Children = @($label, $wrapPanel); Visibility = $null }
            $script:sync = @{
                ItemsControl = [pscustomobject]@{ Items = @($category) }
                configs = @{
                    applicationsHashtable = @{
                        WPFInstallrufus = [pscustomobject]@{ Content = 'Rufus'; Description = 'Onyuklemeli USB surucu olusturma araci (Windows/Linux ISO).'; Category = 'Utilities' }
                        WPFInstallgit = [pscustomobject]@{ Content = 'Git'; Description = 'Distributed version control.'; Category = 'Utilities' }
                    }
                }
                AppCategoryAutoExpanded = @{}
            }

            Find-AppsByNameOrDescription -SearchString 'iso'

            $rufus.Visibility | Should -Be ([Windows.Visibility]::Visible)
            $git.Visibility | Should -Be ([Windows.Visibility]::Collapsed)
        }
    }

    Describe "Invoke-KaanEndpointHardening exclusion cleanup under tr-TR" {
        BeforeAll {
            . (Join-Path $script:repoRoot "functions\public\Invoke-KaanEndpointHardening.ps1")
            # The cleanup decides with Test-KaanRiskyExclusionPath and records what it removes first
            . (Join-Path $script:repoRoot "functions\private\Set-KaanEndpointState.ps1")
            # Shadow the Defender cmdlets so the test never touches the real preferences.
            function Get-MpPreference { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
            function Remove-MpPreference { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string[]]$ExclusionPath) $null = $ExclusionPath  }
        }

        It "removes a whole-drive I:\ exclusion" {
            Mock Get-MpPreference { [pscustomobject]@{ ExclusionPath = @('I:\', 'D:\Games') } }
            Mock Remove-MpPreference { }
            Mock Save-KaanEndpointState { $true }

            Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions | Out-Null

            Should -Invoke Save-KaanEndpointState -Times 1 -Exactly -ParameterFilter { @($ExclusionPaths) -contains 'I:\' }
            Should -Invoke Remove-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -contains 'I:\' }
            Should -Invoke Remove-MpPreference -Times 0 -Exactly -ParameterFilter { $ExclusionPath -contains 'D:\Games' }
        }
    }

    Describe "Test-KaanHealthCheck encrypted DNS detection" -ForEach @(
        @{ Culture = 'tr-TR' },
        @{ Culture = 'en-US' }
    ) {
        BeforeAll {
            . (Join-Path $script:repoRoot "functions\public\Test-KaanHealthCheck.ps1")
        }

        BeforeEach {
            $script:savedTestCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
        }

        AfterEach {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedTestCulture
        }

        It "correctly identifies '<Protocol>' as encrypted under <Culture>" -TestCases @(
            @{ Protocol = 'quic' },
            @{ Protocol = 'QUIC' },
            @{ Protocol = 'Quic' },
            @{ Protocol = 'doh' },
            @{ Protocol = 'DOH' },
            @{ Protocol = 'DoH' },
            @{ Protocol = 'dot' },
            @{ Protocol = 'DOT' },
            @{ Protocol = 'doq' },
            @{ Protocol = 'DOQ' },
            @{ Protocol = 'https' },
            @{ Protocol = 'HTTPS' },
            @{ Protocol = 'tls' },
            @{ Protocol = 'TLS' }
        ) {
            Mock Invoke-RestMethod { [pscustomobject]@{ protocol = $Protocol } }

            $health = Test-KaanHealthCheck
            $dns = $health.Results | Where-Object { $_.Name -eq 'DNS sifreleme canli dogrulama' }

            $dns.Status | Should -Be 'PASS'
            $dns.Summary | Should -BeLike "DNS trafigi sifreli: $Protocol"
        }

        It "flags unencrypted protocol '<Protocol>' as FAIL under <Culture>" -TestCases @(
            @{ Protocol = 'udp' },
            @{ Protocol = 'plain' },
            @{ Protocol = 'tcp' }
        ) {
            Mock Invoke-RestMethod { [pscustomobject]@{ protocol = $Protocol } }

            $health = Test-KaanHealthCheck
            $dns = $health.Results | Where-Object { $_.Name -eq 'DNS sifreleme canli dogrulama' }

            $dns.Status | Should -Be 'FAIL'
            $dns.Summary | Should -BeLike 'DNS duz metin (UDP/53) gidiyor*'
        }
    }
}
