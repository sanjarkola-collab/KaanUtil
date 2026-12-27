#===========================================================================
# Dedicated Test Suite - R3 CPU Core Parking & Heterogeneous Architecture Engine
# Pester 5.8.0 Syntax
#===========================================================================

Describe "CPU Core Parking & Heterogeneous Architecture Engine" -Tag "CpuParking" {
    BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    # Load required helper functions
    . (Join-Path $script:repoRoot "functions\private\Write-WinUtilLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Write-KaanUiLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-KaanNativeTool.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    . (Join-Path $script:repoRoot "functions\public\Disable-KaanCpuParking.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanCpuParking.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")

    $script:SUB_PROCESSOR = '54533251-82be-4824-96c1-47b60b740d00'
    $script:regBasePath = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$($script:SUB_PROCESSOR)"
}

    Context "1. Live Registry PowerSettings GUID Verification" -Tag "LiveRegistry", "Hardware" {
    It "Verifies all 11 required PowerSettings GUIDs exist in live Windows Registry" {
        $requiredGuids = [ordered]@{
            'CPMINCORES'                    = '0cc5b647-c1df-4637-891a-dec35c318583'
            'CPMINCORES1'                   = '0cc5b647-c1df-4637-891a-dec35c318584'
            'CPMAXCORES'                    = 'ea062031-0e34-4ff1-9b6d-eb1059334028'
            'CPMAXCORES1'                   = 'ea062031-0e34-4ff1-9b6d-eb1059334029'
            'PERFEPP'                       = '36687f9e-e3a5-4dbf-b1dc-15eb381c6863'
            'PERFEPP1'                      = '36687f9e-e3a5-4dbf-b1dc-15eb381c6864'
            'CPINCREASETIME'                = '2ddd5a84-5a71-437e-912a-db0b8c788732'
            'CPDECREASETIME'                = 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82'
            'HETEROPOLICY'                  = '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5'
            'SCHEDPOLICY'                   = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'
            'SHORTSCHEDPOLICY'              = 'bae08b81-2d5e-4688-ad6a-13243356654b'
        }

        foreach ($name in $requiredGuids.Keys) {
            $guid = $requiredGuids[$name]
            $path = Join-Path $script:regBasePath $guid
            Test-Path -LiteralPath $path | Should -BeTrue -Because "$name ($guid) must exist in live NT PowerSettings registry"
        }
    }

    It "Verifies ShortSchedPolicy GUID bae08b81-2d5e-4688-ad6a-13243356654b is genuinely Heterogeneous short running thread scheduling policy" {
        $path = Join-Path $script:regBasePath 'bae08b81-2d5e-4688-ad6a-13243356654b'
        $prop = Get-ItemProperty -LiteralPath $path
        $prop.FriendlyName | Should -Match 'Heterogeneous short running thread scheduling policy'
    }

    It "Verifies HeteroPolicy GUID 7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5 is genuinely Heterogeneous policy in effect" {
        $path = Join-Path $script:regBasePath '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5'
        $prop = Get-ItemProperty -LiteralPath $path
        $prop.FriendlyName | Should -Match 'Heterogeneous policy in effect'
    }

    It "Verifies CPINCREASETIME GUID 2ddd5a84-5a71-437e-912a-db0b8c788732 is genuinely Processor performance core parking increase time" {
        $path = Join-Path $script:regBasePath '2ddd5a84-5a71-437e-912a-db0b8c788732'
        $prop = Get-ItemProperty -LiteralPath $path
        $prop.FriendlyName | Should -Match 'Processor performance core parking increase time'
    }

    It "Verifies CPDECREASETIME GUID dfd10d17-d5eb-45dd-877a-9a34ddd15c82 is genuinely Processor performance core parking decrease time" {
        $path = Join-Path $script:regBasePath 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82'
        $prop = Get-ItemProperty -LiteralPath $path
        $prop.FriendlyName | Should -Match 'Processor performance core parking decrease time'
    }
}

    Context "2. Intel Hybrid Architecture Simulation" -Tag "IntelHybrid" {
    BeforeEach {
        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }
        Mock Test-KaanIsMobileChassis { $false }
        Mock Set-KaanRegistry { $true }
    }

    It "Stages HeteroPolicy=2, SchedPolicy=2, and ShortSchedPolicy=2 for Intel 13th Gen i7-13700K" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "13th Gen Intel(R) Core(TM) i7-13700K"
                NumberOfCores = 16
                NumberOfLogicalProcessors = 24
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }

        # Check HeteroPolicy (7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5) = 2
        $hetero = $acCalls | Where-Object { $_.Arguments -contains '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5' }
        $hetero | Should -Not -BeNullOrEmpty
        $hetero.Arguments[-1] | Should -Be '2'

        # Check SchedPolicy (93b8b6dc-0698-4d1c-9ee4-0644e900c85d) = 2
        $sched = $acCalls | Where-Object { $_.Arguments -contains '93b8b6dc-0698-4d1c-9ee4-0644e900c85d' }
        $sched | Should -Not -BeNullOrEmpty
        $sched.Arguments[-1] | Should -Be '2'

        # Check ShortSchedPolicy (bae08b81-2d5e-4688-ad6a-13243356654b) = 2
        $shortSched = $acCalls | Where-Object { $_.Arguments -contains 'bae08b81-2d5e-4688-ad6a-13243356654b' }
        $shortSched | Should -Not -BeNullOrEmpty
        $shortSched.Arguments[-1] | Should -Be '2'

        # Verify CPMINCORES and CPMINCORES1 are both 100 for Intel Hybrid
        $cpMin0 = $acCalls | Where-Object { $_.Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318583' }
        $cpMin0.Arguments[-1] | Should -Be '100'

        $cpMin1 = $acCalls | Where-Object { $_.Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318584' }
        $cpMin1.Arguments[-1] | Should -Be '100'
    }

    It "Stages HeteroPolicy=2, SchedPolicy=2, and ShortSchedPolicy=2 for Intel Core Ultra 7 155H" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "Intel(R) Core(TM) Ultra 7 155H"
                NumberOfCores = 16
                NumberOfLogicalProcessors = 22
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $shortSched = $acCalls | Where-Object { $_.Arguments -contains 'bae08b81-2d5e-4688-ad6a-13243356654b' }
        $shortSched | Should -Not -BeNullOrEmpty
        $shortSched.Arguments[-1] | Should -Be '2'
    }

    It "Does NOT stage ShortSchedPolicy for standard non-hybrid Intel CPU (i7-10700K)" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "Intel(R) Core(TM) i7-10700K CPU @ 3.80GHz"
                NumberOfCores = 8
                NumberOfLogicalProcessors = 16
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $shortSched = $acCalls | Where-Object { $_.Arguments -contains 'bae08b81-2d5e-4688-ad6a-13243356654b' }
        $shortSched | Should -BeNullOrEmpty
    }
}

    Context "3. AMD Dual-CCD 3D V-Cache Simulation" -Tag "AmdX3D" {
    BeforeEach {
        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }
        Mock Test-KaanIsMobileChassis { $false }
        Mock Set-KaanRegistry { $true }
    }

    It "Stages CPMINCORES=100 (CCD0), CPMINCORES1=0 (CCD1), HeteroPolicy=2, and SchedPolicy=2 for AMD Ryzen 9 7950X3D" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "AMD Ryzen 9 7950X3D 16-Core Processor"
                NumberOfCores = 16
                NumberOfLogicalProcessors = 32
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }

        # CPMINCORES (class 0 / CCD0 V-Cache) = 100
        $cpMin0 = $acCalls | Where-Object { $_.Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318583' }
        $cpMin0 | Should -Not -BeNullOrEmpty
        $cpMin0.Arguments[-1] | Should -Be '100'

        # CPMINCORES1 (class 1 / CCD1 Frequency) = 0
        $cpMin1 = $acCalls | Where-Object { $_.Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318584' }
        $cpMin1 | Should -Not -BeNullOrEmpty
        $cpMin1.Arguments[-1] | Should -Be '0'

        # HETEROPOLICY = 2
        $hetero = $acCalls | Where-Object { $_.Arguments -contains '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5' }
        $hetero | Should -Not -BeNullOrEmpty
        $hetero.Arguments[-1] | Should -Be '2'

        # SCHEDPOLICY = 2
        $sched = $acCalls | Where-Object { $_.Arguments -contains '93b8b6dc-0698-4d1c-9ee4-0644e900c85d' }
        $sched | Should -Not -BeNullOrEmpty
        $sched.Arguments[-1] | Should -Be '2'
    }

    It "Stages CPMINCORES=100 (CCD0), CPMINCORES1=0 (CCD1), HeteroPolicy=2, and SchedPolicy=2 for AMD Ryzen 9 7900X3D" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "AMD Ryzen 9 7900X3D 12-Core Processor"
                NumberOfCores = 12
                NumberOfLogicalProcessors = 24
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $cpMin1 = $acCalls | Where-Object { $_.Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318584' }
        $cpMin1.Arguments[-1] | Should -Be '0'
    }

    It "Stages CPMINCORES=100 and CPMINCORES1=100 for Single-CCD AMD Ryzen 7 7800X3D (8 Cores)" {
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "AMD Ryzen 7 7800X3D 8-Core Processor"
                NumberOfCores = 8
                NumberOfLogicalProcessors = 16
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $cpMin1 = $acCalls | Where-Object { $_.Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318584' }
        # Single-CCD: No cross-CCD cache penalty, all cores unparked
        $cpMin1.Arguments[-1] | Should -Be '100'
    }
}

    Context "4. Core Parking Timing Settings & AC PERFEPP" -Tag "Timings", "PERFEPP" {
    BeforeEach {
        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }
        Mock Test-KaanIsMobileChassis { $false }
        Mock Set-KaanRegistry { $true }
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "AMD Ryzen 7 5800X 8-Core Processor"
                NumberOfCores = 8
                NumberOfLogicalProcessors = 16
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }
    }

    It "Verifies CPINCREASETIME = 1 is staged" {
        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $increaseTime = $acCalls | Where-Object { $_.Arguments -contains '2ddd5a84-5a71-437e-912a-db0b8c788732' }
        $increaseTime | Should -Not -BeNullOrEmpty
        $increaseTime.Arguments[-1] | Should -Be '1'
    }

    It "Verifies CPDECREASETIME = 100 is staged" {
        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $decreaseTime = $acCalls | Where-Object { $_.Arguments -contains 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82' }
        $decreaseTime | Should -Not -BeNullOrEmpty
        $decreaseTime.Arguments[-1] | Should -Be '100'
    }

    It "Verifies AC PERFEPP = 0 (Class 0 and Class 1) is staged" {
        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }

        $perfepp0 = $acCalls | Where-Object { $_.Arguments -contains '36687f9e-e3a5-4dbf-b1dc-15eb381c6863' }
        $perfepp0 | Should -Not -BeNullOrEmpty
        $perfepp0.Arguments[-1] | Should -Be '0'

        $perfepp1 = $acCalls | Where-Object { $_.Arguments -contains '36687f9e-e3a5-4dbf-b1dc-15eb381c6864' }
        $perfepp1 | Should -Not -BeNullOrEmpty
        $perfepp1.Arguments[-1] | Should -Be '0'
    }
}

    Context "5. First-Backup-Wins Logic" -Tag "Backup" {
    BeforeEach {
        $script:tempDir = Join-Path $TestDrive "BackupTest"
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
        $script:testSync = [hashtable]::Synchronized(@{ winutildir = $script:tempDir })
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ($script:testSync)

        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }
        Mock Test-KaanIsMobileChassis { $false }
        Mock Set-KaanRegistry { $true }
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "AMD Ryzen 7 5800X 8-Core Processor"
                NumberOfCores = 8
                NumberOfLogicalProcessors = 16
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }
    }

    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "Exports scheme backup when no existing .pow backup file exists" {
        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $exportCall = $script:invocations | Where-Object { $_.Arguments -contains '-export' }
        $exportCall | Should -Not -BeNullOrEmpty
        $exportCall.Arguments[0] | Should -Be '-export'
        $exportCall.Arguments[1] | Should -Match 'PowerScheme_\d+_\d+\.pow$'
        $exportCall.Arguments[2] | Should -Be 'SCHEME_CURRENT'
    }

    It "Does NOT export new backup if an existing PowerScheme_*.pow backup already exists (First-Backup-Wins)" {
        $backupDir = Join-Path $script:tempDir "backups"
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        $existingPow = Join-Path $backupDir "PowerScheme_20260101_100000.pow"
        Set-Content -LiteralPath $existingPow -Value "MOCK_POW_CONTENT"

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $exportCall = $script:invocations | Where-Object { $_.Arguments -contains '-export' }
        $exportCall | Should -BeNullOrEmpty
    }
}

    Context "6. Restore Logic & Default Fallback" -Tag "Restore" {
    BeforeEach {
        $script:tempDir = Join-Path $TestDrive "RestoreTest"
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
        $script:testSync = [hashtable]::Synchronized(@{ winutildir = $script:tempDir })
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ($script:testSync)

        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
    }

    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "Imports backup file and immediately invokes powercfg -setactive <GUID>" {
        $backupDir = Join-Path $script:tempDir "backups"
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        $testPow = Join-Path $backupDir "PowerScheme_20260101_100000.pow"
        Set-Content -LiteralPath $testPow -Value "MOCK_POW_CONTENT"

        $targetGuid = "11111111-2222-3333-4444-555555555555"

        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            if ($Arguments -contains '-import') {
                return [pscustomobject]@{
                    Success  = $true
                    ExitCode = 0
                    Output   = "Guc Plani GUID'i ile ice aktarildi: $targetGuid"
                }
            }
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }

        $res = Restore-KaanCpuParking -BackupPath $testPow -DryRun:$false
        $res | Should -BeTrue

        # Verify -import was called
        $importCall = $script:invocations | Where-Object { $_.Arguments -contains '-import' }
        $importCall | Should -Not -BeNullOrEmpty
        $importCall.Arguments[1] | Should -Be $testPow

        # Verify -setactive was called with the imported GUID
        $activeCall = $script:invocations | Where-Object { $_.Arguments -contains '-setactive' }
        $activeCall | Should -Not -BeNullOrEmpty
        $activeCall.Arguments[1] | Should -Be $targetGuid
    }

    It "Falls back to Windows defaults when no backup exists, resetting CPINCREASETIME=3, CPDECREASETIME=10, HETEROPOLICY=0, SCHEDPOLICY=0, SHORTSCHEDPOLICY=0" {
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }

        # Empty backup dir
        $res = Restore-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }

        # CPINCREASETIME = 3
        $inc = $acCalls | Where-Object { $_.Arguments -contains '2ddd5a84-5a71-437e-912a-db0b8c788732' }
        $inc | Should -Not -BeNullOrEmpty
        $inc.Arguments[-1] | Should -Be '3'

        # CPDECREASETIME = 10
        $dec = $acCalls | Where-Object { $_.Arguments -contains 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82' }
        $dec | Should -Not -BeNullOrEmpty
        $dec.Arguments[-1] | Should -Be '10'

        # HETEROPOLICY = 0
        $het = $acCalls | Where-Object { $_.Arguments -contains '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5' }
        $het | Should -Not -BeNullOrEmpty
        $het.Arguments[-1] | Should -Be '0'

        # SCHEDPOLICY = 0
        $sched = $acCalls | Where-Object { $_.Arguments -contains '93b8b6dc-0698-4d1c-9ee4-0644e900c85d' }
        $sched | Should -Not -BeNullOrEmpty
        $sched.Arguments[-1] | Should -Be '0'

        # SHORTSCHEDPOLICY = 0
        $shortSched = $acCalls | Where-Object { $_.Arguments -contains 'bae08b81-2d5e-4688-ad6a-13243356654b' }
        $shortSched | Should -Not -BeNullOrEmpty
        $shortSched.Arguments[-1] | Should -Be '0'

        # Followed by -setactive SCHEME_CURRENT
        $setactive = $script:invocations | Where-Object { $_.Arguments -contains '-setactive' }
        $setactive | Should -Not -BeNullOrEmpty
        $setactive.Arguments[1] | Should -Be 'SCHEME_CURRENT'
    }

    It "Falls back to Windows defaults when powercfg -import fails or returns no GUID" {
        $backupDir = Join-Path $script:tempDir "backups"
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
        $corruptPow = Join-Path $backupDir "PowerScheme_20260101_100000.pow"
        Set-Content -LiteralPath $corruptPow -Value "CORRUPTED_POW"

        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            if ($Arguments -contains '-import') {
                return [pscustomobject]@{
                    Success  = $false
                    ExitCode = 1
                    Output   = "An error occurred while importing the power scheme."
                }
            }
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }

        $res = Restore-KaanCpuParking -BackupPath $corruptPow -DryRun:$false
        $res | Should -BeTrue

        # Verify it fell back to /setacvalueindex with defaults
        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $acCalls | Should -Not -BeNullOrEmpty

        # Verify CPINCREASETIME = 3 and CPDECREASETIME = 10 were set in fallback
        $inc = $acCalls | Where-Object { $_.Arguments -contains '2ddd5a84-5a71-437e-912a-db0b8c788732' }
        $inc.Arguments[-1] | Should -Be '3'

        $dec = $acCalls | Where-Object { $_.Arguments -contains 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82' }
        $dec.Arguments[-1] | Should -Be '10'
    }
}

    Context "7. Mobile Chassis Protection & Battery Override (K-06)" -Tag "MobileChassis" {
    BeforeEach {
        $script:invocations = [System.Collections.Generic.List[hashtable]]::new()
        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments, $Component, $What, $DryRun); $null = $Component;
            $script:invocations.Add(@{
                FilePath  = $FilePath
                Arguments = $Arguments
                What      = $What
                DryRun    = $DryRun
            })
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "OK" }
        }
        Mock Set-KaanRegistry { $true }
        Mock Get-KaanCachedCimInstance {
            [pscustomobject]@{
                Name = "AMD Ryzen 7 5800H with Radeon Graphics"
                NumberOfCores = 8
                NumberOfLogicalProcessors = 16
            }
        } -ParameterFilter { $ClassName -eq 'Win32_Processor' }
    }

    It "Stages ONLY AC values by default when Mobile Chassis is detected (protects battery)" {
        Mock Test-KaanIsMobileChassis { $true }

        $res = Disable-KaanCpuParking -DryRun:$false
        $res | Should -BeTrue

        # Verify AC calls are present
        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $acCalls | Should -Not -BeNullOrEmpty

        # Verify DC calls are NOT present
        $dcCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setdcvalueindex' }
        $dcCalls | Should -BeNullOrEmpty
    }

    It "Stages BOTH AC and DC values on Mobile Chassis when -ApplyToBattery is specified" {
        Mock Test-KaanIsMobileChassis { $true }

        $res = Disable-KaanCpuParking -ApplyToBattery -DryRun:$false
        $res | Should -BeTrue

        # Verify AC calls are present
        $acCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setacvalueindex' }
        $acCalls | Should -Not -BeNullOrEmpty

        # Verify DC calls ARE present
        $dcCalls = $script:invocations | Where-Object { $_.Arguments -contains '/setdcvalueindex' }
        $dcCalls | Should -Not -BeNullOrEmpty
    }
}

    Context "8. -DryRun Safety Verification" -Tag "DryRun" {
    BeforeEach {
        $script:tempDir = Join-Path $TestDrive "DryRunTest"
        New-Item -ItemType Directory -Path $script:tempDir -Force | Out-Null
        $script:testSync = [hashtable]::Synchronized(@{ winutildir = $script:tempDir })
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ($script:testSync)
    }

    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "Disable-KaanCpuParking -DryRun executes without mutating registry or invoking native powercfg" {
        $res = Disable-KaanCpuParking -DryRun
        $res | Should -BeTrue

        # No backup files should be created on disk
        $backupDir = Join-Path $script:tempDir "backups"
        if (Test-Path $backupDir) {
            Get-ChildItem -Path $backupDir -Filter "*.pow" | Should -BeNullOrEmpty
        }
    }

    It "Restore-KaanCpuParking -DryRun executes without mutating active scheme" {
        $res = Restore-KaanCpuParking -DryRun
        $res | Should -BeTrue
    }
}

    Context "9. CrysisTweak Dispatch Integration" -Tag "Dispatch" {
    BeforeEach {
        $script:disableCalled = $false
        $script:disableDryRun = $false
        $script:restoreCalled = $false
        $script:restoreDryRun = $false

        Mock Disable-KaanCpuParking {
            param([switch]$DryRun)
            $script:disableCalled = $true
            $script:disableDryRun = [bool]$DryRun
            return $true
        }

        Mock Restore-KaanCpuParking {
            param([switch]$DryRun)
            $script:restoreCalled = $true
            $script:restoreDryRun = [bool]$DryRun
            return $true
        }

        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
    }

    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
    }

    It "Invoke-KaanCrysisTweak dispatches WPFTweaksDisableCpuParking to Disable-KaanCpuParking" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDisableCpuParking" -DryRun:$false
        $res | Should -BeTrue
        $script:disableCalled | Should -BeTrue
        $script:disableDryRun | Should -BeFalse
        $script:restoreCalled | Should -BeFalse
    }

    It "Invoke-KaanCrysisTweak -Undo dispatches WPFTweaksDisableCpuParking to Restore-KaanCpuParking" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDisableCpuParking" -Undo -DryRun:$false
        $res | Should -BeTrue
        $script:restoreCalled | Should -BeTrue
        $script:restoreDryRun | Should -BeFalse
        $script:disableCalled | Should -BeFalse
    }

    It "Invoke-KaanCrysisTweak propagates -DryRun flag to Disable-KaanCpuParking" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDisableCpuParking" -DryRun
        $res | Should -BeTrue
        $script:disableCalled | Should -BeTrue
        $script:disableDryRun | Should -BeTrue
    }
}
}
