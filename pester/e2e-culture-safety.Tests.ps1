#===========================================================================
# Tests - E2E Culture Safety (tr-TR vs Invariant / en-US)
# Features: Feature 1 (Test-KaanHealthCheck QUIC) & Feature 2 (Invoke-KaanStealerHunter LOLBINs)
# Tiers: Tier 1 (Feature Coverage) & Tier 2 (Boundary & Corner Cases)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Test-KaanHealthCheck.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanStealerHunter.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    # Stubs for telemetry and logging
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
}

Describe "E2E Culture Safety - Turkish Culture Invariance" {

    Describe "Regex Culture Mechanics (Tier 2 Baseline)" {
        BeforeEach {
            $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
        }
        AfterEach {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        }

        It "demonstrates that default -match is culture-sensitive under tr-TR" {
            # In Turkish culture: 'I' lowercases to 'ı' (U+0131), 'i' uppercases to 'İ' (U+0130)
            ('quic' -match '(?i)QUIC') | Should -BeFalse
            ('WSCRIPT.EXE' -match '\b(wscript)\b') | Should -BeFalse
        }

        It "demonstrates that CultureInvariant regex correctly matches under tr-TR" {
            [regex]::IsMatch('quic', '(?i)QUIC', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) | Should -BeTrue
            [regex]::IsMatch('WSCRIPT.EXE', '\b(wscript)\b', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) | Should -BeTrue
        }
    }

    Describe "Feature 1: Test-KaanHealthCheck DNS Encryption Verification" {
        BeforeEach {
            $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            Mock Get-NetIPConfiguration { @() }
            Mock Get-NetRoute { @() }
            Mock Get-DnsClientGlobalSetting { [pscustomobject]@{ UseDevolution = $false } }
            Mock Get-Service { [pscustomobject]@{ Status = 'Stopped'; Name = 'Dnscache' } }
            Mock Test-Path { $false }
            Mock Get-ItemProperty { $null }
            Mock Resolve-DnsName { $null }
        }

        AfterEach {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        }

        Context "Protocol evaluations under standard en-US culture (Tier 1)" {
            BeforeEach {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = 'en-US'
            }

            It "flags protocol 'doh' as encrypted (PASS)" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'doh' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
                $dnsCheck.Summary | Should -Match 'DNS trafigi sifreli: doh'
            }

            It "flags protocol 'DOT' as encrypted (PASS)" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'DOT' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
            }

            It "flags protocol 'HTTPS' as encrypted (PASS)" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'HTTPS' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
            }

            It "flags unencrypted UDP 'udp/53' as unencrypted (FAIL)" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'udp/53' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'FAIL'
                $dnsCheck.Summary | Should -Match 'sifreleme DOGRULANAMADI'
            }
        }

        Context "Protocol evaluations under Turkish tr-TR culture (Tier 2)" {
            BeforeEach {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
            }

            It "flags protocol 'quic' as encrypted under tr-TR culture" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'quic' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
                $dnsCheck.Summary | Should -Match 'DNS trafigi sifreli: quic'
            }

            It "flags protocol 'QUIC' in uppercase as encrypted under tr-TR culture" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'QUIC' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
            }

            It "flags protocol 'doq' as encrypted under tr-TR culture" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'doq' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
            }

            It "flags protocol 'DoH' with mixed case as encrypted under tr-TR culture" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'DoH' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
            }

            It "flags protocol 'tls' in lowercase as encrypted under tr-TR culture" {
                Mock Invoke-RestMethod { [pscustomobject]@{ protocol = 'tls' } }
                $report = Test-KaanHealthCheck
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'PASS'
            }

            It "skips online check safely when -SkipOnline is specified" {
                $report = Test-KaanHealthCheck -SkipOnline
                $dnsCheck = @($report.Results | Where-Object { $_.Name -match 'DNS sifreleme' })[0]
                $dnsCheck.Status | Should -Be 'SKIP'
            }
        }
    }

    Describe "Feature 2: Invoke-KaanStealerHunter LOLBIN Threat Detection" {
        BeforeEach {
            $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            Mock Get-CimInstance { @() }
            Mock Get-ChildItem { @() }
            Mock Get-AuthenticodeSignature { [pscustomobject]@{ Status = 'Valid' } }
        }

        AfterEach {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        }

        Context "LOLBIN detection under Turkish tr-TR culture (Tier 1 & Tier 2)" {
            BeforeEach {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
            }

            It "detects uppercase WSCRIPT.EXE pointing to AppData under tr-TR culture" {
                Mock Test-Path { $LiteralPath -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' }
                Mock Get-ItemProperty {
                    [pscustomobject]@{
                        SuspiciousUpdater = 'C:\WINDOWS\SYSTEM32\WSCRIPT.EXE //B //NOLOGO C:\Users\Kaan\AppData\Local\Temp\dropper.vbs'
                    }
                }

                $report = Invoke-KaanStealerHunter
                $finding = @($report | Where-Object { $_.Target -eq 'SuspiciousUpdater' })
                $finding.Count | Should -Be 1
                $finding[0].Category | Should -Be 'Zararli Baslangic Kaliciligi'
                $finding[0].Severity | Should -Be 'Yuksek'
            }

            It "detects uppercase CSCRIPT.EXE pointing to Temp under tr-TR culture" {
                Mock Test-Path { $LiteralPath -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' }
                Mock Get-ItemProperty {
                    [pscustomobject]@{
                        CscriptTask = 'C:\WINDOWS\SYSTEM32\CSCRIPT.EXE //B C:\Windows\Temp\payload.vbs'
                    }
                }

                $report = Invoke-KaanStealerHunter
                $finding = @($report | Where-Object { $_.Target -eq 'CscriptTask' })
                $finding.Count | Should -Be 1
                $finding[0].Severity | Should -Be 'Yuksek'
            }

            It "detects uppercase MSHTA.EXE pointing to Users\Public under tr-TR culture" {
                Mock Test-Path { $LiteralPath -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' }
                Mock Get-ItemProperty {
                    [pscustomobject]@{
                        MshtaPayload = 'C:\WINDOWS\SYSTEM32\MSHTA.EXE C:\Users\Public\script.hta'
                    }
                }

                $report = Invoke-KaanStealerHunter
                $finding = @($report | Where-Object { $_.Target -eq 'MshtaPayload' })
                $finding.Count | Should -Be 1
            }

            It "detects uppercase RUNDLL32.EXE pointing to ProgramData under tr-TR culture" {
                Mock Test-Path { $LiteralPath -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' }
                Mock Get-ItemProperty {
                    [pscustomobject]@{
                        RundllDrop = 'C:\WINDOWS\SYSTEM32\RUNDLL32.EXE C:\ProgramData\evil.dll,EntryPoint'
                    }
                }

                $report = Invoke-KaanStealerHunter
                $finding = @($report | Where-Object { $_.Target -eq 'RundllDrop' })
                $finding.Count | Should -Be 1
            }

            It "detects uppercase REGSVR32.EXE pointing to AppData under tr-TR culture" {
                Mock Test-Path { $LiteralPath -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' }
                Mock Get-ItemProperty {
                    [pscustomobject]@{
                        RegsvrDrop = 'C:\WINDOWS\SYSTEM32\REGSVR32.EXE /s C:\Users\Kaan\AppData\Roaming\test.ocx'
                    }
                }

                $report = Invoke-KaanStealerHunter
                $finding = @($report | Where-Object { $_.Target -eq 'RegsvrDrop' })
                $finding.Count | Should -Be 1
            }

            It "does not falsely flag benign system binaries not targeting suspicious paths" {
                Mock Test-Path { $LiteralPath -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' }
                Mock Get-ItemProperty {
                    [pscustomobject]@{
                        BenignTool = 'C:\Windows\System32\wscript.exe C:\Windows\System32\Printing_Admin_Scripts\en-US\prnport.vbs'
                    }
                }

                $report = Invoke-KaanStealerHunter
                $finding = @($report | Where-Object { $_.Target -eq 'BenignTool' })
                $finding.Count | Should -Be 0
            }
        }
    }
}
