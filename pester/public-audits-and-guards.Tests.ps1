#===========================================================================
# Tests - Previously Untested Public Audit, Guard, Snapshot & Network Cmdlets
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $files = @(
        'functions\public\Get-KaanDeveloperPortListenerAudit.ps1',
        'functions\public\Get-KaanTrimPolicyAudit.ps1',
        'functions\public\Set-KaanDevFirewallRules.ps1',
        'functions\public\Set-KaanAudioLatencyTuning.ps1',
        'functions\public\Undo-KaanVpnGuard.ps1',
        'functions\public\Clear-KaanNonNextDns.ps1',
        'functions\public\Export-KaanDiagnosticsReport.ps1',
        'functions\public\Invoke-KaanStateSnapshot.ps1',
        'functions\public\Restore-KaanStateSnapshot.ps1',
        'functions\public\Invoke-KaanEventLogAudit.ps1',
        'functions\public\Invoke-KaanStartupAudit.ps1',
        'functions\public\Optimize-KaanStorageHealth.ps1',
        'functions\public\Test-KaanDnsLeak.ps1',
        'functions\private\New-KaanSnapshotDocument.ps1',
        'functions\private\New-KaanResult.ps1'
    )
    foreach ($rel in $files) {
        $fp = Join-Path $script:repoRoot $rel
        if (Test-Path -LiteralPath $fp -PathType Leaf) { . $fp }
    }

    function Write-KaanUiLog {
        param($Level, $Component, $Message)
        $null = $Level, $Component, $Message
    }
    function Unregister-KaanVpnGuard {
        param([switch]$DryRun)
        return [pscustomobject]@{ DryRun = [bool]$DryRun; Success = $true }
    }
    function Get-KaanSecurityDashboard {
        return [pscustomobject]@{ SecurityScore = 88; LsaProtection = $true; DoHActive = $true }
    }
    function Set-KaanMmcssTuning {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')]
        param([switch]$DryRun)
        $null = $DryRun
        return $script:mockMmcssOk
    }
    function Restore-KaanMmcssTuning {
        param([switch]$DryRun)
        $null = $DryRun
        return $script:mockMmcssOk
    }
    function Get-KaanTelemetrySnapshot {
        return [pscustomobject]@{ AllowTelemetry = 0 }
    }
    function Get-NetFirewallRule {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim mocked by Pester.')]
        param($DisplayName, $ErrorAction)
        $null = $DisplayName, $ErrorAction
        return $null
    }
    function New-NetFirewallRule {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim mocked by Pester.')]
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test shim mocked by Pester.')]
        param($DisplayName, $Description, $Direction, $Action, $Protocol, $LocalPort, [Alias('Profile')]$FwProfile, $LocalAddress, $RemoteAddress, $ErrorAction)
        $null = $DisplayName, $Description, $Direction, $Action, $Protocol, $LocalPort, $FwProfile, $LocalAddress, $RemoteAddress, $ErrorAction
        return $null
    }
    function Remove-NetFirewallRule {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim mocked by Pester.')]
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test shim mocked by Pester.')]
        param([Parameter(ValueFromPipeline = $true)]$InputObject, $ErrorAction)
        process {
            $null = $InputObject, $ErrorAction
        }
    }
    $script:mockMmcssOk = $true
}

Describe 'Get-KaanDeveloperPortListenerAudit' {
    It 'returns DryRun contract without invoking network queries' {
        $res = Get-KaanDeveloperPortListenerAudit -DryRun
        $res.Audit | Should -Be 'DeveloperPortListeners'
        $res.Mode | Should -Be 'DryRun'
        $res.Success | Should -BeTrue
        $res.FindingCount | Should -Be 0
    }

    It 'classifies loopback vs wildcard exposure on mocked listeners' {
        Mock Get-Process { @([pscustomobject]@{ Id = 1234; ProcessName = 'node'; Path = 'C:\node.exe' }) }
        Mock Get-NetTCPConnection {
            @(
                [pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 3000; OwningProcess = 1234 },
                [pscustomobject]@{ LocalAddress = '0.0.0.0'; LocalPort = 8080; OwningProcess = 1234 },
                [pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 443; OwningProcess = 1234 }
            )
        }
        Mock Get-NetUDPEndpoint { @() }

        $res = Get-KaanDeveloperPortListenerAudit
        $res.Success | Should -BeTrue
        $res.FindingCount | Should -Be 2
        $res.NetworkBoundCount | Should -Be 1
    }
}

Describe 'Get-KaanTrimPolicyAudit' {
    It 'returns DryRun shape safely' {
        $res = Get-KaanTrimPolicyAudit -DryRun
        $res.Audit | Should -Be 'TrimPolicy'
        $res.Mode | Should -Be 'DryRun'
        $res.Success | Should -BeTrue
    }

    It 'reads NTFS/ReFS policy safely under tr-TR thread culture without mutating culture' {
        $saved = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            Mock Get-ItemProperty {
                [pscustomobject]@{ NtfsDisableDeleteNotify = 0; RefsDisableDeleteNotify = 1 }
            }
            $res = Get-KaanTrimPolicyAudit
            $res.Audit | Should -Be 'TrimPolicy'
            @($res.Policies).Count | Should -Be 2
            [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -Be 'tr-TR'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $saved
        }
    }
}

Describe 'Set-KaanDevFirewallRules' {
    It 'defaults to Domain,Private and keeps Public excluded unless requested' {
        $dryDef = Set-KaanDevFirewallRules -Ports @(3000, 8080, 3000) -DryRun
        $dryDef.Profiles | Should -Be 'Domain,Private'
        $dryDef.Ports | Should -Be @(3000, 8080)
        $dryDef.Success | Should -BeTrue

        $dryPub = Set-KaanDevFirewallRules -Ports @(3000) -IncludePublic -DryRun
        $dryPub.Profiles | Should -Be 'Domain,Private,Public'

        $dryRem = Set-KaanDevFirewallRules -Remove -DryRun
        $dryRem.Action | Should -Be 'Remove'
        $dryRem.Success | Should -BeTrue
    }

    It 'applies LoopbackOnly addresses when creating rules and fails closed when NetSecurity missing' {
        $script:fwCaptured = $null
        Mock Get-NetFirewallRule { $null }
        Mock New-NetFirewallRule {
            param($LocalAddress, $RemoteAddress)
            $script:fwCaptured = @{ LocalAddress = $LocalAddress; RemoteAddress = $RemoteAddress }
        }
        $res = Set-KaanDevFirewallRules -Ports @(5173) -LoopbackOnly
        $res.Success | Should -BeTrue
        $script:fwCaptured.LocalAddress | Should -Be @('127.0.0.1', '::1')
        $script:fwCaptured.RemoteAddress | Should -Be @('127.0.0.1', '::1')

        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'New-NetFirewallRule' }
        $missing = Set-KaanDevFirewallRules -Ports @(5173)
        $missing.Success | Should -BeFalse
    }
}

Describe 'Set-KaanAudioLatencyTuning & Restore-KaanAudioLatencyTuning' {
    It 'supports DryRun and reports failure when MMCSS delegate returns false on non-DryRun call' {
        $script:mockMmcssOk = $true
        Set-KaanAudioLatencyTuning -DryRun | Should -BeTrue
        Restore-KaanAudioLatencyTuning -DryRun | Should -BeTrue

        $script:mockMmcssOk = $false
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HKLM:*' }
        Mock Set-ItemProperty { } -ParameterFilter { $LiteralPath -like 'HKLM:*' }
        Set-KaanAudioLatencyTuning | Should -BeFalse
        Restore-KaanAudioLatencyTuning | Should -BeFalse
        $script:mockMmcssOk = $true
    }
}

Describe 'Undo-KaanVpnGuard & Clear-KaanNonNextDns' {
    It 'delegates Undo-KaanVpnGuard -DryRun and runs Clear-KaanNonNextDns -DryRun safely' {
        $vpn = Undo-KaanVpnGuard -DryRun
        $vpn.DryRun | Should -BeTrue
        $vpn.Success | Should -BeTrue

        Clear-KaanNonNextDns -ProfileId 'abc123' -DryRun | Should -BeTrue
    }
}

Describe 'Export-KaanDiagnosticsReport' {
    It 'returns planned HTML path without writing file in DryRun and writes valid HTML otherwise' {
        $target = Join-Path $TestDrive 'diag_report.html'
        Mock Get-NetTCPConnection { @([pscustomobject]@{ LocalAddress = '127.0.0.1'; LocalPort = 8080; OwningProcess = 100 }) }

        $dryPath = Export-KaanDiagnosticsReport -OutputPath $target -DryRun
        $dryPath | Should -Be $target
        Test-Path -LiteralPath $target | Should -BeFalse

        $realPath = Export-KaanDiagnosticsReport -OutputPath $target
        $realPath | Should -Be $target
        Test-Path -LiteralPath $target | Should -BeTrue
        [IO.File]::ReadAllText($target, [Text.Encoding]::UTF8) | Should -Match '88 / 100'
    }
}

Describe 'Invoke-KaanStateSnapshot & Restore-KaanStateSnapshot' {
    It 'rejects missing and tampered snapshot files and passes valid SHA-256 snapshot in DryRun' {
        $missing = Restore-KaanStateSnapshot -SnapshotPath (Join-Path $TestDrive 'nope.json') -DryRun
        $missing.Success | Should -BeFalse

        $snapFile = Join-Path $TestDrive 'snap_ok.json'
        $doc = New-KaanSnapshotDocument -State ([ordered]@{ TimestampUtc = '2026-12-30T00:00:00Z'; BcdSettings = @{} }) -Format 'KaanUtil-Snapshot-v3' -Depth 6 -HeaderInfo ([ordered]@{ CreatedAtUtc = '2026-12-30T00:00:00Z' })
        [IO.File]::WriteAllText($snapFile, $doc.Text, [Text.Encoding]::UTF8)

        $ok = Restore-KaanStateSnapshot -SnapshotPath $snapFile -DryRun
        $ok.Success | Should -BeTrue
        $ok.Changed | Should -BeFalse

        $tamperedFile = Join-Path $TestDrive 'snap_tampered.json'
        [IO.File]::WriteAllText($tamperedFile, $doc.Text.Replace('2026-12-30', '2099-01-01'), [Text.Encoding]::UTF8)
        $bad = Restore-KaanStateSnapshot -SnapshotPath $tamperedFile -DryRun
        $bad.Success | Should -BeFalse
    }

    It 'captures snapshot document via Invoke-KaanStateSnapshot' {
        $snapOut = Join-Path $TestDrive 'captured_snap.json'
        $res = Invoke-KaanStateSnapshot -OutputPath $snapOut
        $res | Should -Not -BeNullOrEmpty
        $res.Success | Should -BeTrue
        $res.Sha256 | Should -Match '^[0-9A-Fa-f]{64}$'
        Test-Path -LiteralPath $snapOut | Should -BeTrue
    }
}

Describe 'Invoke-KaanEventLogAudit, Invoke-KaanStartupAudit, Optimize-KaanStorageHealth & Test-KaanDnsLeak' {
    It 'maps mocked event log IDs to severity levels in Invoke-KaanEventLogAudit' {
        Mock Get-WinEvent {
            param($FilterHashtable)
            if ($FilterHashtable.LogName -eq 'Security') {
                return @([pscustomobject]@{ TimeCreated = Get-Date; Id = 1102; Message = 'Audit log cleared' })
            }
            return @()
        }
        $rows = @(Invoke-KaanEventLogAudit -Hours 1)
        $rows.Count | Should -Be 1
        $rows[0].Severity | Should -Be 'Kritik'
        $rows[0].EventId | Should -Be 1102
    }

    It 'completes Invoke-KaanStartupAudit -NoDialog -DryRun without mutating system' {
        $res = Invoke-KaanStartupAudit -NoDialog -DryRun
        $null -ne $res | Should -BeTrue
    }

    It 'runs Optimize-KaanStorageHealth -DryRun without invoking Optimize-Volume' {
        Mock Get-Volume { @([pscustomobject]@{ DriveType = 'Fixed'; DriveLetter = 'C'; Size = 500GB; SizeRemaining = 200GB; FileSystemType = 'NTFS' }) }
        Optimize-KaanStorageHealth -DryRun | Should -BeTrue
    }

    It 'returns DryRun contract from Test-KaanDnsLeak -DryRun without network traffic' {
        $res = Test-KaanDnsLeak -DryRun
        $res.Success | Should -BeTrue
        $res.Count | Should -Be 0
        @($res.Servers).Count | Should -Be 0
    }
}
