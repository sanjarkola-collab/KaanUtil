#===========================================================================
# Tests - CrysisConfig driver status panel (Update-KaanDriverStatusPanel.ps1)
#===========================================================================
# Read-only by design: the device query and the interface post are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Update-KaanDriverStatusPanel.ps1")

    function Invoke-WPFUIThread { param([scriptblock]$ScriptBlock, [hashtable]$Parameters = @{}, [switch]$Async, [switch]$PassThru) $null = $ScriptBlock, $Parameters, $Async, $PassThru  }
    function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    function script:New-KaanTestDevice {
        param([string]$Name, [int]$Problem, [string]$Class = 'System')
        [pscustomobject]@{ Name = $Name; Class = $Class; Problem = $Problem }
    }
}

Describe "Get-KaanDriverStatusSnapshot" {
    It "does not touch the network when KaanUtil runs offline" {
        Mock New-Object { throw "no socket expected" } -ParameterFilter { $TypeName -eq 'System.Net.Sockets.TcpClient' }
        Mock Get-PnpDevice { @() }

        $snapshot = Get-KaanDriverStatusSnapshot -ForcedOffline

        $snapshot.Online | Should -BeFalse
        $snapshot.ForcedOffline | Should -BeTrue
        Should -Invoke New-Object -Times 0 -Exactly -ParameterFilter { $TypeName -eq 'System.Net.Sockets.TcpClient' }
    }

    It "keeps only devices whose status is not OK" {
        Mock Get-PnpDevice {
            @([pscustomobject]@{ FriendlyName = 'Ag'; Class = 'Net'; Status = 'Error'; ConfigManagerErrorCode = 28 },
                [pscustomobject]@{ FriendlyName = 'Disk'; Class = 'DiskDrive'; Status = 'OK'; ConfigManagerErrorCode = 0 })
        }

        $snapshot = Get-KaanDriverStatusSnapshot -ForcedOffline

        @($snapshot.Devices).Count | Should -Be 1
        $snapshot.Devices[0].Name | Should -Be 'Ag'
        $snapshot.Devices[0].Problem | Should -Be 28
    }

    It "reports a failed device query instead of an empty, healthy list" {
        Mock Get-PnpDevice { throw "erisim reddedildi" }

        $snapshot = Get-KaanDriverStatusSnapshot -ForcedOffline

        $snapshot.ReadError | Should -Match 'erisim reddedildi'
    }
}

Describe "Update-KaanDriverStatusUi" {
    BeforeEach {
        $script:posted = $null
        Mock Invoke-WPFUIThread { $script:posted = $Parameters }
    }

    It "offers repair only when a driver install can fix something" {
        $snapshot = [pscustomobject]@{ Online = $true; ForcedOffline = $false; ReadError = $null; Time = Get-Date
            Devices = @((New-KaanTestDevice 'Fare' 24), (New-KaanTestDevice 'Kart' 22)) }

        Update-KaanDriverStatusUi -Snapshot $snapshot

        $script:posted.HasProblems | Should -BeFalse
        @($script:posted.Chips).Count | Should -Be 2
    }

    It "lists devices without a driver first and enables repair" {
        $snapshot = [pscustomobject]@{ Online = $false; ForcedOffline = $false; ReadError = $null; Time = Get-Date
            Devices = @((New-KaanTestDevice 'A-bagli degil' 24), (New-KaanTestDevice 'Z-surucu yok' 28)) }

        Update-KaanDriverStatusUi -Snapshot $snapshot

        $script:posted.HasProblems | Should -BeTrue
        $script:posted.Chips[0].Name | Should -Be 'Z-surucu yok'
        $script:posted.Chips[0].Missing | Should -BeTrue
        $script:posted.NetworkText | Should -BeLike 'Ağ yok*'
    }

    It "caps the chips and says how many more there are" {
        $devices = 1..11 | ForEach-Object { New-KaanTestDevice "Aygit $_" 28 }
        $snapshot = [pscustomobject]@{ Online = $true; ForcedOffline = $false; ReadError = $null; Time = Get-Date; Devices = $devices }

        Update-KaanDriverStatusUi -Snapshot $snapshot

        @($script:posted.Chips).Count | Should -Be 8
        $script:posted.MoreText | Should -Be '+3 aygıt daha'
    }

    It "says so when KaanUtil runs offline" {
        $snapshot = [pscustomobject]@{ Online = $false; ForcedOffline = $true; ReadError = $null; Time = Get-Date; Devices = @() }

        Update-KaanDriverStatusUi -Snapshot $snapshot

        $script:posted.NetworkText | Should -BeLike 'Çevrimdışı kip*'
        $script:posted.SummaryText | Should -Be 'Tüm aygıtlar çalışıyor.'
    }
}

Describe "Update-KaanDriverStatusPanel" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{})
        Mock Invoke-WPFRunspace { [pscustomobject]@{ IsCompleted = $false } }
    }

    It "measures in the background, never on the calling thread" {
        Mock Get-KaanDriverStatusSnapshot { throw "must not run here" }

        Update-KaanDriverStatusPanel

        Should -Invoke Invoke-WPFRunspace -Times 1 -Exactly
        Should -Invoke Get-KaanDriverStatusSnapshot -Times 0 -Exactly
        $script:sync.KaanDriverStatusBusy | Should -BeTrue
    }

    It "reuses a result less than a minute old unless forced" {
        $script:sync.KaanDriverStatusAt = Get-Date

        Update-KaanDriverStatusPanel
        Should -Invoke Invoke-WPFRunspace -Times 0 -Exactly

        Update-KaanDriverStatusPanel -Force
        Should -Invoke Invoke-WPFRunspace -Times 1 -Exactly
    }

    It "does not start a second refresh while one runs" {
        $script:sync.KaanDriverStatusBusy = $true

        Update-KaanDriverStatusPanel -Force

        Should -Invoke Invoke-WPFRunspace -Times 0 -Exactly
    }

    It "releases the busy flag when the worker cannot start" {
        Mock Invoke-WPFRunspace { throw "havuz kapali" }

        Update-KaanDriverStatusPanel -Force

        $script:sync.KaanDriverStatusBusy | Should -BeFalse
    }
}
